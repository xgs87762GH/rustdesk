import 'package:flutter_hbb/desktop/widgets/control_center.dart';
import 'package:flutter_hbb/desktop/widgets/resolution_adaptor.dart';
import 'package:flutter_test/flutter_test.dart';

/// Guards the discovery problem reported by the user: "控制中心没看见", and the
/// follow-up "看不懂控制中心的操作按钮": every control-center button must carry
/// a plain-language description so it explains itself.
void main() {
  test('control center always exposes the adaptive submenu', () {
    const spec = ControlCenterSpec(
      hasMultipleDisplays: false,
      hasVirtualDisplay: false,
      isDefaultConnection: true,
      isFullscreen: false,
    );
    expect(spec.exposesAdaptiveSettings, isTrue);
    final ids = spec.entries().map((e) => e.id).toList();
    expect(ids, contains('window_adaptive'));
    expect(ids, contains('more_display'));
    expect(ids, contains('fullscreen'));
    expect(ids, contains('close'));
  });

  test('every control center entry explains what it does', () {
    const spec = ControlCenterSpec(
      hasMultipleDisplays: true,
      hasVirtualDisplay: true,
      isDefaultConnection: true,
      isFullscreen: false,
    );
    for (final entry in spec.entries()) {
      expect(
        entry.description,
        isNotNull,
        reason: '${entry.id} must have a description',
      );
      expect(entry.description!.trim(), isNotEmpty);
    }
  });

  test('control center hides display switching for single monitor', () {
    const spec = ControlCenterSpec(
      hasMultipleDisplays: false,
      hasVirtualDisplay: false,
      isDefaultConnection: true,
      isFullscreen: false,
    );
    final ids = spec.entries().map((e) => e.id).toList();
    expect(ids, isNot(contains('next_display')));
    expect(ids, isNot(contains('virtual_display')));
    expect(ids.last, 'close');
  });

  test('fullscreen label flips with state', () {
    const windowed = ControlCenterSpec(
      hasMultipleDisplays: false,
      hasVirtualDisplay: false,
      isDefaultConnection: true,
      isFullscreen: false,
    );
    const fullscreen = ControlCenterSpec(
      hasMultipleDisplays: false,
      hasVirtualDisplay: false,
      isDefaultConnection: true,
      isFullscreen: true,
    );
    expect(
      windowed.entries().firstWhere((e) => e.id == 'fullscreen').label,
      'Fullscreen',
    );
    expect(
      fullscreen.entries().firstWhere((e) => e.id == 'fullscreen').label,
      'Exit fullscreen',
    );
  });

  test('every adaptive mode option has a plain-language description', () {
    final values = kAdaptiveModeOptions.map((o) => o.value).toList();
    expect(values, [
      ResolutionFitMode.followLocal,
      ResolutionFitMode.followScreen,
      ResolutionFitMode.keepRemote,
    ]);
    for (final option in kAdaptiveModeOptions) {
      expect(option.description.trim(), isNotEmpty,
          reason: '${option.value} needs an explanation');
    }
    // The mode that touches the controlled PC must say it is restored.
    final followScreen = kAdaptiveModeOptions
        .firstWhere((o) => o.value == ResolutionFitMode.followScreen);
    expect(followScreen.description, contains('restored'));
    // The default mode must state it never resizes the controlled PC.
    final followLocal = kAdaptiveModeOptions
        .firstWhere((o) => o.value == ResolutionFitMode.followLocal);
    expect(followLocal.description, contains('not changed'));
  });

  test('adaptive status label explains the mode and applied size', () {
    const fit = ResolutionFitState(
      mode: ResolutionFitMode.followLocal,
      trigger: ResolutionFitTrigger.realtime,
      appliedLabel: '1920×1080',
    );
    final local = adaptiveStatusLabel(fit);
    expect(local, contains('Follow local window'));
    expect(local, contains('1920×1080'));
    expect(local, contains('controlled PC is not changed'));

    const screen = ResolutionFitState(
      mode: ResolutionFitMode.followScreen,
      trigger: ResolutionFitTrigger.realtime,
      appliedLabel: '2560×1440',
    );
    final matched = adaptiveStatusLabel(
      screen,
      originalWidth: 1920,
      originalHeight: 1080,
    );
    expect(matched, contains('Follow local screen'));
    expect(matched, contains('2560×1440'));
    expect(matched, contains('restores 1920×1080'));

    const noRes = ResolutionFitState(
      mode: ResolutionFitMode.keepRemote,
      trigger: ResolutionFitTrigger.manual,
    );
    final keep = adaptiveStatusLabel(noRes);
    expect(keep, contains('Keep remote resolution'));
    expect(keep, contains('not changed'));
  });
}
