import 'package:flutter_hbb/desktop/widgets/control_center.dart';
import 'package:flutter_hbb/desktop/widgets/resolution_adaptor.dart';
import 'package:flutter_test/flutter_test.dart';

/// Guards the discovery problem reported by the user: "控制中心没看见".
///
/// The adaptive settings used to live only inside the Display Settings gear,
/// so a user looking for a UU-style 控制中心 found nothing. These tests pin the
/// control-center structure and its adaptive submenu entry.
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
    expect(ids, contains('fullscreen'));
    expect(ids, contains('close'));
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

  test('adaptive status label includes the applied resolution', () {
    const fit = ResolutionFitState(
      mode: ResolutionFitMode.followLocal,
      trigger: ResolutionFitTrigger.realtime,
      appliedLabel: '1920×1080',
    );
    expect(adaptiveStatusLabel(fit), contains('Follow local window'));
    expect(adaptiveStatusLabel(fit), contains('1920×1080'));

    const noRes = ResolutionFitState(
      mode: ResolutionFitMode.keepRemote,
      trigger: ResolutionFitTrigger.manual,
    );
    expect(adaptiveStatusLabel(noRes), 'Keep remote resolution');
  });
}
