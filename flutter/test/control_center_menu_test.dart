import 'dart:ui' show Offset, Size;

import 'package:flutter_hbb/desktop/widgets/control_center.dart';
import 'package:flutter_hbb/desktop/widgets/resolution_adaptor.dart';
import 'package:flutter_test/flutter_test.dart';

/// Guards the A3 control center contract (方案 A3 · 分类标签页): four tabs,
/// six icon tiles per tab, no deeper nested menu, and every tile carries a
/// live current value. Also keeps the plain-language adaptive helpers covered.
void main() {
  test('control center has four ordered tabs with six tiles each', () {
    expect(
      kControlCenterTabs.map((t) => t.id).toList(),
      [
        ControlCenterTabId.common,
        ControlCenterTabId.display,
        ControlCenterTabId.collab,
        ControlCenterTabId.session,
      ],
    );
    expect(
      kControlCenterTabs.map((t) => t.label).toList(),
      ['Common', 'Screen', 'Collaborate', 'Session'],
    );
    for (final tab in kControlCenterTabs) {
      expect(tab.tiles.length, 6, reason: '${tab.id} must keep six tiles');
      final ids = tab.tiles.map((t) => t.id).toSet();
      expect(ids.length, tab.tiles.length,
          reason: '${tab.id} has duplicate tile ids');
      for (final tile in tab.tiles) {
        expect(tile.label.trim(), isNotEmpty,
            reason: '${tab.id}/${tile.id} needs a label');
      }
    }
  });

  test('tabs expose the expected tiles', () {
    Map<String, List<String>> tileIds() => {
          for (final tab in kControlCenterTabs)
            tab.id: tab.tiles.map((t) => t.id).toList(),
        };
    final ids = tileIds();
    expect(ids[ControlCenterTabId.common], [
      ControlCenterTileId.virtualDisplay,
      ControlCenterTileId.switchDisplay,
      ControlCenterTileId.adaptive,
      ControlCenterTileId.quality,
      ControlCenterTileId.sound,
      ControlCenterTileId.fullscreen,
    ]);
    expect(ids[ControlCenterTabId.display], [
      ControlCenterTileId.quality,
      ControlCenterTileId.codec,
      ControlCenterTileId.displayOptions,
      ControlCenterTileId.sound,
      ControlCenterTileId.virtualDisplay,
      ControlCenterTileId.sessionInfo,
    ]);
    expect(ids[ControlCenterTabId.collab], [
      ControlCenterTileId.security,
      ControlCenterTileId.fileClipboard,
      ControlCenterTileId.textChat,
      ControlCenterTileId.inputDevices,
      ControlCenterTileId.toolsRecord,
      ControlCenterTileId.moreTools,
    ]);
    expect(ids[ControlCenterTabId.session], [
      ControlCenterTileId.sessionInfo,
      ControlCenterTileId.fullscreen,
      ControlCenterTileId.refresh,
      ControlCenterTileId.screenshot,
      ControlCenterTileId.record,
      ControlCenterTileId.close,
    ]);
    // The disconnect tile must stay the only dangerous action.
    final closeTiles = [
      for (final tab in kControlCenterTabs)
        for (final tile in tab.tiles)
          if (tile.danger) tile.id
    ];
    expect(closeTiles, [ControlCenterTileId.close]);
  });

  test('control center always exposes the adaptive tile', () {
    const spec = ControlCenterSpec(
      hasMultipleDisplays: false,
      hasVirtualDisplay: false,
      isDefaultConnection: true,
      isFullscreen: false,
    );
    expect(spec.exposesAdaptiveSettings, isTrue);
    final common =
        kControlCenterTabs.firstWhere((t) => t.id == ControlCenterTabId.common);
    expect(
        common.tiles.map((t) => t.id), contains(ControlCenterTileId.adaptive));
  });

  test('capability flags disable tiles without changing the layout', () {
    const single = ControlCenterSpec(
      hasMultipleDisplays: false,
      hasVirtualDisplay: false,
      isDefaultConnection: true,
      isFullscreen: false,
      canScreenshot: false,
      canRecord: false,
    );
    expect(single.isTileEnabled(ControlCenterTileId.switchDisplay), isFalse);
    expect(single.isTileEnabled(ControlCenterTileId.virtualDisplay), isFalse);
    expect(single.isTileEnabled(ControlCenterTileId.adaptive), isTrue);
    expect(single.isTileEnabled(ControlCenterTileId.screenshot), isFalse);
    expect(single.isTileEnabled(ControlCenterTileId.record), isFalse);
    expect(single.isTileEnabled(ControlCenterTileId.fullscreen), isTrue);
    expect(single.isTileEnabled(ControlCenterTileId.refresh), isTrue);
    expect(single.isTileEnabled(ControlCenterTileId.close), isTrue);
    // Layout is still six tiles per tab in every capability combination.
    for (final tab in kControlCenterTabs) {
      expect(tab.tiles.length, 6);
    }

    const multi = ControlCenterSpec(
      hasMultipleDisplays: true,
      hasVirtualDisplay: true,
      isDefaultConnection: true,
      isFullscreen: false,
    );
    expect(multi.isTileEnabled(ControlCenterTileId.switchDisplay), isTrue);
    expect(multi.isTileEnabled(ControlCenterTileId.virtualDisplay), isTrue);
    expect(multi.isTileEnabled(ControlCenterTileId.screenshot), isTrue);
    expect(multi.isTileEnabled(ControlCenterTileId.record), isTrue);

    const nonDefault = ControlCenterSpec(
      hasMultipleDisplays: false,
      hasVirtualDisplay: false,
      isDefaultConnection: false,
      isFullscreen: false,
    );
    for (final id in [
      ControlCenterTileId.adaptive,
      ControlCenterTileId.quality,
      ControlCenterTileId.sound,
      ControlCenterTileId.codec,
      ControlCenterTileId.displayOptions,
    ]) {
      expect(nonDefault.isTileEnabled(id), isFalse, reason: id);
    }
    expect(nonDefault.isTileEnabled(ControlCenterTileId.sessionInfo), isTrue);
    expect(nonDefault.isTileEnabled(ControlCenterTileId.close), isTrue);
  });

  test('fullscreen tile label and icon flip with state', () {
    final fullscreenTile = kControlCenterTabs
        .expand((t) => t.tiles)
        .firstWhere((t) => t.id == ControlCenterTileId.fullscreen);
    expect(controlCenterTileLabel(fullscreenTile, isFullscreen: false),
        'Fullscreen');
    expect(controlCenterTileLabel(fullscreenTile, isFullscreen: true),
        'Exit fullscreen');
    expect(controlCenterTileIcon(fullscreenTile, isFullscreen: false),
        isNot(controlCenterTileIcon(fullscreenTile, isFullscreen: true)));
    final other = kControlCenterTabs
        .expand((t) => t.tiles)
        .firstWhere((t) => t.id == ControlCenterTileId.close);
    expect(controlCenterTileLabel(other, isFullscreen: true), other.label);
  });

  test('adaptive tile value shows the active mode and applied size', () {
    const local = ResolutionFitState(
      mode: ResolutionFitMode.followLocal,
      trigger: ResolutionFitTrigger.realtime,
      appliedLabel: '1920×1080',
    );
    expect(adaptiveShortTitle(ResolutionFitMode.followLocal), 'Follow window');
    expect(adaptiveTileValue(local), 'Follow window · 1920×1080');

    const screen = ResolutionFitState(
      mode: ResolutionFitMode.followScreen,
      trigger: ResolutionFitTrigger.realtime,
      appliedLabel: '2560×1440',
    );
    expect(adaptiveShortTitle(ResolutionFitMode.followScreen), 'Follow screen');
    expect(adaptiveTileValue(screen), 'Follow screen · 2560×1440');

    const keep = ResolutionFitState(
      mode: ResolutionFitMode.keepRemote,
      trigger: ResolutionFitTrigger.manual,
    );
    expect(adaptiveShortTitle(ResolutionFitMode.keepRemote), 'Keep remote');
    expect(adaptiveTileValue(keep), 'Keep remote');

    const fixed = ResolutionFitState(
      mode: ResolutionFitMode.fixed,
      trigger: ResolutionFitTrigger.manual,
      appliedLabel: '1600×900',
    );
    expect(adaptiveShortTitle(ResolutionFitMode.fixed), 'Custom resolution');
    expect(adaptiveTileValue(fixed), 'Custom resolution · 1600×900');

    // The translate hook keeps the mode part localised.
    expect(
      adaptiveTileValue(local, translateText: (s) => '[$s]'),
      '[Follow window] · 1920×1080',
    );
  });

  test('tile values format session state for display', () {
    expect(displayPositionLabel(0, 2), '1 / 2');
    expect(displayPositionLabel(1, 2), '2 / 2');
    expect(displayPositionLabel(5, 2), '1 / 2');
    expect(displayPositionLabel(0, 0), '');

    expect(imageQualityLabel('best'), 'Good image quality');
    expect(imageQualityLabel('balanced'), 'Balanced');
    expect(imageQualityLabel('low'), 'Optimize reaction time');
    expect(imageQualityLabel('custom'), 'Custom');
    expect(imageQualityLabel(null), 'Good image quality');
    expect(qualityTileValue('balanced', translateText: (s) => '[$s]'),
        '[Balanced]');

    expect(codecPreferenceLabel('auto', activeCodec: 'H.264'), 'Auto (H.264)');
    expect(codecPreferenceLabel('auto'), 'Auto');
    expect(codecPreferenceLabel(null), 'Auto');
    expect(codecPreferenceLabel('h264'), 'H264');
    expect(codecPreferenceLabel('H265'), 'H265');
    expect(
      codecPreferenceLabel('auto',
          activeCodec: 'AV1', translateText: (s) => '自动'),
      '自动 (AV1)',
    );

    expect(viewStyleLabel('original'), 'Scale original');
    expect(viewStyleLabel('custom'), 'Scale custom');
    expect(viewStyleLabel('adaptive'), 'Scale adaptive');
    expect(viewStyleLabel(null), 'Scale adaptive');
    expect(
      displayOptionsTileValue(viewStyle: 'adaptive', trueColor: false),
      'Scale adaptive · True color off',
    );
    expect(
      displayOptionsTileValue(viewStyle: 'original', trueColor: true),
      'Scale original · True color on',
    );

    expect(soundTileValue(muted: false), 'Playing remote sound');
    expect(soundTileValue(muted: true), 'Muted');
    expect(recordingTileValue(false), 'Not recording');
    expect(recordingTileValue(true), 'Recording');

    expect(
        sessionInfoTileValue(direct: true, delay: '12 ms'), 'Direct · 12 ms');
    expect(
        sessionInfoTileValue(direct: false, delay: '48 ms'), 'Relay · 48 ms');
    expect(sessionInfoTileValue(direct: true), 'Direct');
    expect(sessionInfoTileValue(), 'Session info');

    expect(privacyTileValue(privacyOn: false, inputBlocked: false),
        'Privacy mode off · Input unlocked');
    expect(privacyTileValue(privacyOn: true, inputBlocked: true),
        'Privacy mode on · Input locked');

    expect(
      fileClipboardTileValue(fileCopy: true, clipboardDisabled: false),
      'File copy on · Clipboard on',
    );
    expect(
      fileClipboardTileValue(fileCopy: false, clipboardDisabled: true),
      'File copy off · Clipboard off',
    );
    expect(fileClipboardTileValue(), 'File & clipboard');

    expect(
      inputTileValue(showRemoteCursor: true, viewOnly: false, swapMouse: false),
      'Remote cursor on · Control enabled',
    );
    expect(
      inputTileValue(showRemoteCursor: false, viewOnly: true, swapMouse: true),
      'Remote cursor off · View only · Left/right swapped',
    );
    expect(inputTileValue(), 'Input & devices');

    expect(
      virtualDisplayTileValue(
        supported: false,
        rustDeskIdd: false,
        amyuniIdd: false,
        rustDeskCount: 0,
        amyuniCount: 0,
      ),
      'Not available',
    );
    expect(
      virtualDisplayTileValue(
        supported: true,
        rustDeskIdd: true,
        amyuniIdd: false,
        rustDeskCount: 2,
        amyuniCount: 0,
      ),
      '2 / 4',
    );
    expect(
      virtualDisplayTileValue(
        supported: true,
        rustDeskIdd: false,
        amyuniIdd: true,
        rustDeskCount: 0,
        amyuniCount: 3,
      ),
      '3',
    );
    expect(
      virtualDisplayTileValue(
        supported: true,
        rustDeskIdd: false,
        amyuniIdd: false,
        rustDeskCount: 0,
        amyuniCount: 0,
      ),
      'Add / remove',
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

  test('fullscreen floating button geometry keeps it on screen', () {
    const screen = Size(1920, 1080);
    // Default (1, 0) pins the button to the top-right corner.
    expect(fullscreenControlCenterPosition(screen, const Offset(1, 0)),
        const Offset(1920 - 38 - 12, 12));
    // (0, 1) pins it to the bottom-left corner.
    expect(fullscreenControlCenterPosition(screen, const Offset(0, 1)),
        const Offset(12, 1080 - 38 - 12));
    // Out-of-range normalized values are clamped inside the screen.
    expect(fullscreenControlCenterPosition(screen, const Offset(2, -1)),
        const Offset(1920 - 38 - 12, 12));
    // Round trip: absolute -> normalized -> absolute.
    const dropped = Offset(640, 360);
    final normalized = fullscreenControlCenterNormalize(screen, dropped);
    expect(fullscreenControlCenterPosition(screen, normalized), dropped);
    // Tiny screens never produce negative offsets.
    const tiny = Size(30, 30);
    expect(fullscreenControlCenterPosition(tiny, const Offset(1, 0)),
        const Offset(12, 12));
  });
}
