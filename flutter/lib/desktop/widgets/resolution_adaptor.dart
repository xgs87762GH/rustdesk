import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';

/// How the remote display resolution relates to the local window.
class ResolutionFitMode {
  /// Follow the local window: automatically pick and apply the remote
  /// resolution that best matches the local window size (like UU Remote's
  /// "follow local" / adaptive resolution).
  static const followLocal = 'auto';

  /// Keep the remote resolution untouched.
  static const keepRemote = 'original';

  /// A fixed resolution was picked manually from the resolution list.
  static const fixed = 'fixed';
}

const String kOptionResolutionFitMode = 'resolution-fit-mode';

String resolutionFitMode() {
  final value = bind.getLocalFlutterOption(k: kOptionResolutionFitMode);
  if (value == ResolutionFitMode.followLocal ||
      value == ResolutionFitMode.keepRemote ||
      value == ResolutionFitMode.fixed) {
    return value;
  }
  return ResolutionFitMode.followLocal;
}

Future<void> setResolutionFitMode(String mode) async {
  await bind.setLocalFlutterOption(k: kOptionResolutionFitMode, v: mode);
}

/// Watches the local window size and keeps the remote display resolution in
/// sync with it while [ResolutionFitMode.followLocal] is active.
class ResolutionAutoFit with WidgetsBindingObserver {
  final String id;
  final FFI ffi;

  static final Map<String, ResolutionAutoFit> _instances = {};

  Timer? _debounce;
  bool _started = false;
  bool _applying = false;
  DateTime _lastApply = DateTime.fromMillisecondsSinceEpoch(0);

  ResolutionAutoFit({required this.id, required this.ffi});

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
  }

  void dispose() {
    _started = false;
    _debounce?.cancel();
    _debounce = null;
    WidgetsBinding.instance.removeObserver(this);
    if (_instances[id] == this) {
      _instances.remove(id);
    }
  }

  @override
  void didChangeMetrics() {
    if (!_started) return;
    _schedule(const Duration(milliseconds: 650));
  }

  /// Called once the session is ready (peer info and first image received).
  void onSessionReady() {
    if (!_started) return;
    _schedule(const Duration(milliseconds: 900));
  }

  void _schedule(Duration delay) {
    _debounce?.cancel();
    _debounce = Timer(delay, () {
      unawaited(applyAutoFit());
    });
  }

  Size? _localWindowPixels() {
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
  Resolution? pickTarget(Size target) {
    final ffiModel = ffi.ffiModel;
    final pi = ffiModel.pi;
    final w = target.width.round();
    final h = target.height.round();
    if (ffiModel.isVirtualDisplayResolution) {
      final vw = w.clamp(640, 7680);
      final vh = h.clamp(480, 4320);
      return Resolution(vw - vw % 2, vh - vh % 2);
    }
    final list = pi.resolutions;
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

  /// Applies the best matching resolution when the follow-local mode is on.
  /// [force] is used when the user explicitly picks "follow local window".
  Future<void> applyAutoFit({bool force = false}) async {
    if (!_started || _applying) return;
    if (!force && resolutionFitMode() != ResolutionFitMode.followLocal) return;
    if (!_canAutoFit()) return;
    final target = _localWindowPixels();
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
        return;
      }
    }
    final now = DateTime.now();
    if (!force &&
        now.difference(_lastApply).inMilliseconds < 800) {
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
    } catch (e) {
      debugPrint('auto fit resolution failed: $e');
    } finally {
      _applying = false;
    }
  }
}
