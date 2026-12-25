import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';

/// How the remote display resolution relates to the local window / screen.
class ResolutionFitMode {
  /// Fit the remote image to the local *canvas viewport* (the image area,
  /// excluding toolbars/borders/DPI). UU Remote's "follow local window":
  /// the window adapts to the remote resolution, NOT the other way round, so
  /// this mode never touches the controlled machine's display settings and
  /// therefore can never leave the mouse coordinates out of sync.
  static const followLocal = 'auto';

  /// Match the remote display resolution to the local monitor's native
  /// resolution. This is a real remote display change.
  static const followScreen = 'screen';

  /// Keep the remote resolution untouched.
  static const keepRemote = 'original';

  /// A fixed resolution was picked manually from the resolution list.
  static const fixed = 'fixed';
}

/// When the automatic fit is allowed to change the peer's resolution.
class ResolutionFitTrigger {
  /// Re-fit whenever the local canvas viewport changes (debounced).
  static const realtime = 'realtime';

  /// Only re-fit when the local window is fullscreen / maximized. Avoids
  /// constantly changing the peer's display while resizing a small window.
  static const fullscreen = 'fullscreen';

  /// Never re-fit automatically; only when the user taps "Fit now".
  static const manual = 'manual';
}

const String kOptionResolutionFitMode = 'resolution-fit-mode';
const String kOptionResolutionFitTrigger = 'resolution-fit-trigger';

String resolutionFitMode() {
  final value = bind.getLocalFlutterOption(k: kOptionResolutionFitMode);
  if (value == ResolutionFitMode.followLocal ||
      value == ResolutionFitMode.followScreen ||
      value == ResolutionFitMode.keepRemote ||
      value == ResolutionFitMode.fixed) {
    return value;
  }
  return ResolutionFitMode.followLocal;
}

Future<void> setResolutionFitMode(String mode) async {
  await bind.setLocalFlutterOption(k: kOptionResolutionFitMode, v: mode);
}

String resolutionFitTrigger() {
  final value = bind.getLocalFlutterOption(k: kOptionResolutionFitTrigger);
  if (value == ResolutionFitTrigger.realtime ||
      value == ResolutionFitTrigger.fullscreen ||
      value == ResolutionFitTrigger.manual) {
    return value;
  }
  return ResolutionFitTrigger.realtime;
}

Future<void> setResolutionFitTrigger(String trigger) async {
  await bind.setLocalFlutterOption(k: kOptionResolutionFitTrigger, v: trigger);
}

/// A snapshot of the current adaptive-fit state, exposed to the UI so the
/// result of auto-fit is visible instead of being a black box.
class ResolutionFitState {
  final String mode;
  final String trigger;
  final Size? target;
  final String? appliedLabel;
  final bool oneToOne;

  const ResolutionFitState({
    required this.mode,
    required this.trigger,
    this.target,
    this.appliedLabel,
    this.oneToOne = false,
  });

  ResolutionFitState copyWith({
    String? mode,
    String? trigger,
    Size? target,
    String? appliedLabel,
    bool? oneToOne,
  }) =>
      ResolutionFitState(
        mode: mode ?? this.mode,
        trigger: trigger ?? this.trigger,
        target: target ?? this.target,
        appliedLabel: appliedLabel ?? this.appliedLabel,
        oneToOne: oneToOne ?? this.oneToOne,
      );
}

/// Watches the local window size and keeps the remote display resolution in
/// sync with it while an automatic fit mode is active.
class ResolutionAutoFit with WidgetsBindingObserver {
  final String id;
  final FFI ffi;

  static final Map<String, ResolutionAutoFit> _instances = {};

  /// Current state for UI display (HUD / toolbar badge).
  final ValueNotifier<ResolutionFitState> state = ValueNotifier(
    const ResolutionFitState(
      mode: ResolutionFitMode.followLocal,
      trigger: ResolutionFitTrigger.realtime,
    ),
  );

  Timer? _debounce;
  bool _started = false;
  bool _applying = false;
  DateTime _lastApply = DateTime.fromMillisecondsSinceEpoch(0);

  ResolutionAutoFit({required this.id, required this.ffi}) {
    refreshState();
  }

  static ResolutionAutoFit? find(String id) => _instances[id];

  static ResolutionAutoFit create({required String id, required FFI ffi}) {
    final old = _instances[id];
    old?.dispose();
    final instance = ResolutionAutoFit(id: id, ffi: ffi);
    _instances[id] = instance;
    return instance;
  }

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    refreshState();
  }

  void dispose() {
    _started = false;
    _debounce?.cancel();
    _debounce = null;
    WidgetsBinding.instance.removeObserver(this);
    state.dispose();
    if (_instances[id] == this) {
      _instances.remove(id);
    }
  }

  /// Publishes the current persisted mode/trigger to [state] for the UI.
  void refreshState() {
    state.value = state.value.copyWith(
      mode: resolutionFitMode(),
      trigger: resolutionFitTrigger(),
    );
  }

  @override
  void didChangeMetrics() {
    if (!_started) return;
    // A window move across monitors or a DPI change does not go through
    // updateViewStyle(); refresh the cached DPR here so the rendered image
    // keeps matching the canvas (otherwise it overflows and the canvas drifts
    // whenever the mouse moves).
    ffi.canvasModel.refreshScaleForDprChange();
    _schedule(const Duration(milliseconds: 650));
  }

  /// Called once the session is ready (peer info and first image received).
  void onSessionReady() {
    if (!_started) return;
    refreshState();
    _schedule(const Duration(milliseconds: 900));
  }

  void _schedule(Duration delay) {
    _debounce?.cancel();
    _debounce = Timer(delay, () {
      unawaited(applyAutoFit());
    });
  }

  /// Physical pixel size of the *canvas viewport* (the remote image area),
  /// excluding toolbars, tab bar, window borders and drag-to-resize padding,
  /// and accounting for the display's device pixel ratio.
  ///
  /// This is the key fix for "follow local resolution is inaccurate": using
  /// `platformDispatcher.views.first.physicalSize` measured the whole window
  /// including chrome, so the chosen remote resolution was always too large.
  Size? localCanvasPixels() {
    try {
      final canvas = ffi.canvasModel;
      final logical = canvas.getSize();
      final dpr = canvas.devicePixelRatio > 0 ? canvas.devicePixelRatio : 1.0;
      final w = logical.width * dpr;
      final h = logical.height * dpr;
      if (w < 200 || h < 200) return null;
      return Size(w, h);
    } catch (_) {
      return null;
    }
  }

  /// Physical pixel size of the local display the window lives on.
  Size? localScreenPixels() {
    try {
      final views = WidgetsBinding.instance.platformDispatcher.views;
      if (views.isEmpty) return null;
      final size = views.first.physicalSize;
      if (size.width < 200 || size.height < 200) return null;
      return size;
    } catch (_) {
      return null;
    }
  }

  /// Whether the local window covers (almost) the whole screen, i.e. it is
  /// fullscreen or maximized. Used by [ResolutionFitTrigger.fullscreen].
  bool _isWindowExpanded() {
    final canvas = localCanvasPixels();
    final screen = localScreenPixels();
    if (canvas == null || screen == null) return false;
    return canvas.width >= screen.width * 0.9 &&
        canvas.height >= screen.height * 0.9;
  }

  /// Whether the mode changes the controlled machine's display resolution.
  ///
  /// `followLocal` only fits the local canvas and must never call
  /// `sessionChangeResolution`; doing so used to leave the negotiated remote
  /// resolution out of step with what the canvas expected, which made the
  /// image drift whenever the mouse moved.
  bool _changesRemoteResolution(String mode) =>
      mode == ResolutionFitMode.followScreen;

  bool _canAutoFit() {
    final pi = ffi.ffiModel.pi;
    if (!pi.isSet.value) return false;
    if (!ffi.ffiModel.keyboard) return false;
    if (pi.currentDisplay == kAllDisplayValue) return false;
    if (pi.platform == kPeerPlatformAndroid) return false;
    if (pi.platform == kPeerPlatformLinux && pi.isWayland) return false;
    if (pi.resolutions.isEmpty && !ffi.ffiModel.isVirtualDisplayResolution) {
      return false;
    }
    return true;
  }

  /// Picks the supported remote resolution that best matches [target].
  /// Virtual displays accept arbitrary even dimensions; physical displays
  /// pick the closest entry from [pi.resolutions] weighted by aspect ratio.
  Resolution? pickTarget(Size target) => chooseBestResolution(
        target,
        ffi.ffiModel.pi.resolutions,
        isVirtualDisplay: ffi.ffiModel.isVirtualDisplayResolution,
      );

  /// Pure resolution-selection logic, separated from FFI for testability.
  /// Virtual displays use clamped even dimension matching the canvas exactly;
  /// physical displays pick the closest supported entry by aspect ratio + size.
  static Resolution? chooseBestResolution(
    Size target,
    List<Resolution> list, {
    bool isVirtualDisplay = false,
  }) {
    final w = target.width.round();
    final h = target.height.round();
    if (w <= 0 || h <= 0) return null;
    if (isVirtualDisplay) {
      final vw = w.clamp(640, 7680);
      final vh = h.clamp(480, 4320);
      return Resolution(vw - vw % 2, vh - vh % 2);
    }
    if (list.isEmpty) return null;
    final targetRatio = w / h;
    Resolution? best;
    double bestScore = double.infinity;
    for (final r in list) {
      if (r.width <= 0 || r.height <= 0) continue;
      final ratio = r.width / r.height;
      final ratioDiff = (ratio - targetRatio).abs() / targetRatio;
      final sizeDiff =
          ((r.width - w).abs() / w + (r.height - h).abs() / h) / 2;
      // Aspect ratio mismatch matters more than a few pixels of size.
      final score = ratioDiff * 4 + sizeDiff;
      if (score < bestScore) {
        bestScore = score;
        best = r;
      }
    }
    return best;
  }

  /// Applies the best matching resolution when an automatic fit mode is on.
  ///
  /// `followLocal` is a *local view* mode and never touches the controlled
  /// machine; it only records the canvas target for the HUD. Only
  /// `followScreen` (and explicit `Fit now` while in that mode) issues a real
  /// `sessionChangeResolution`.
  /// [force] is used when the user explicitly picks a fit mode or taps
  /// "Fit now", bypassing the trigger and throttle checks.
  Future<void> applyAutoFit({bool force = false}) async {
    if (!_started || _applying) return;
    // A session that is closing must not resize the peer again while the
    // original resolution is being restored.
    if (ffi.closed || ffi.id.isEmpty) return;
    final mode = resolutionFitMode();
    // Local fit never changes the remote resolution.
    if (!_changesRemoteResolution(mode)) {
      final target = localCanvasPixels();
      state.value = state.value.copyWith(
        target: target,
        appliedLabel: target == null ? null : _resolveLocalLabel(target),
        oneToOne: true,
      );
      return;
    }
    if (!force) {
      final trigger = resolutionFitTrigger();
      if (trigger == ResolutionFitTrigger.manual) return;
      if (trigger == ResolutionFitTrigger.fullscreen && !_isWindowExpanded()) {
        return;
      }
    }
    if (!_canAutoFit()) return;
    // "Follow screen" uses the local monitor's native resolution.
    final target = localScreenPixels();
    if (target == null) return;
    final resolution = pickTarget(target);
    if (resolution == null) return;
    final pi = ffi.ffiModel.pi;
    final rect = ffi.ffiModel.rect;
    final scale = pi.scaleOfDisplay(pi.currentDisplay);
    if (rect != null && scale > 0) {
      final curW = (rect.width / scale).round();
      final curH = (rect.height / scale).round();
      if ((curW - resolution.width).abs() <= 2 &&
          (curH - resolution.height).abs() <= 2) {
        state.value = state.value.copyWith(
          target: target,
          appliedLabel: '${resolution.width}×${resolution.height}',
          oneToOne: true,
        );
        return;
      }
    }
    final now = DateTime.now();
    if (!force && now.difference(_lastApply).inMilliseconds < 800) {
      return;
    }
    _applying = true;
    _lastApply = now;
    try {
      await bind.sessionChangeResolution(
        sessionId: ffi.sessionId,
        display: pi.currentDisplay,
        width: resolution.width,
        height: resolution.height,
      );
      state.value = state.value.copyWith(
        target: target,
        appliedLabel: '${resolution.width}×${resolution.height}',
        oneToOne: true,
      );
    } catch (e) {
      debugPrint('auto fit resolution failed: $e');
      state.value = state.value.copyWith(
        oneToOne: false,
        appliedLabel: null,
      );
    } finally {
      _applying = false;
    }
  }

  /// Best-effort label for the local fit mode: the canvas target size, so the
  /// menu can show what the image is being fitted to.
  String? _resolveLocalLabel(Size target) {
    final w = target.width.round();
    final h = target.height.round();
    if (w <= 0 || h <= 0) return null;
    return '$w×$h';
  }
}
