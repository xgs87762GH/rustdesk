import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/resolution_adaptor.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('fit modes and triggers have distinct stable identifiers', () {
    expect(ResolutionFitMode.followLocal, 'auto');
    expect(ResolutionFitMode.followScreen, 'screen');
    expect(ResolutionFitMode.keepRemote, 'original');
    expect(ResolutionFitMode.fixed, 'fixed');
    expect({
      ResolutionFitMode.followLocal,
      ResolutionFitMode.followScreen,
      ResolutionFitMode.keepRemote,
      ResolutionFitMode.fixed,
    }.length, 4);

    expect(ResolutionFitTrigger.realtime, 'realtime');
    expect(ResolutionFitTrigger.fullscreen, 'fullscreen');
    expect(ResolutionFitTrigger.manual, 'manual');
  });

  test('virtual display matches canvas with even dimensions', () {
    final r = ResolutionAutoFit.chooseBestResolution(
      const Size(1365, 769),
      const [],
      isVirtualDisplay: true,
    );
    expect(r, isNotNull);
    expect(r!.width.isEven, isTrue);
    expect(r.height.isEven, isTrue);
    expect((r.width - 1365).abs(), lessThanOrEqualTo(1));
    expect((r.height - 769).abs(), lessThanOrEqualTo(1));
  });

  test('virtual display clamps extreme targets', () {
    final small = ResolutionAutoFit.chooseBestResolution(
      const Size(100, 100),
      const [],
      isVirtualDisplay: true,
    );
    expect(small!.width, 640);
    expect(small.height, 480);
  });

  test('physical display picks closest aspect ratio, ignores invalid entries',
      () {
    final list = <Resolution>[
      Resolution(1920, 1080),
      Resolution(1280, 720),
      Resolution(800, 600),
      Resolution(0, 0),
    ];
    final r = ResolutionAutoFit.chooseBestResolution(
      const Size(1900, 1060),
      list,
    );
    expect(r, isNotNull);
    expect(r!.width, 1920);
    expect(r.height, 1080);

    final r4x3 = ResolutionAutoFit.chooseBestResolution(
      const Size(810, 610),
      list,
    );
    expect(r4x3, isNotNull);
    expect(r4x3!.width, 800);
    expect(r4x3.height, 600);
  });

  test('returns null for empty list or invalid target on physical display', () {
    expect(
      ResolutionAutoFit.chooseBestResolution(const Size(0, 0), const []),
      isNull,
    );
    expect(
      ResolutionAutoFit.chooseBestResolution(
        const Size(1920, 1080),
        const [],
      ),
      isNull,
    );
  });
}
