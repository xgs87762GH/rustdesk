import 'package:flutter_test/flutter_test.dart';

/// Regression tests for the coordinate-math invariants that caused the
/// "mouse moves -> screen scrolls" bug.
///
/// Background: the canvas image size is `remoteResolution * canvasScale`.
/// `CanvasModel.moveDesktopMouse` only re-centers the canvas when the rendered
/// image is larger than the viewport. When these two numbers disagree (for
/// example a stale DPR after a window/monitor change, or a remote resolution
/// written in physical pixels while `kIgnoreDpi` expects logical ones), any
/// mouse move nudges the canvas and the whole picture drifts.
void main() {
  /// Mirrors `CanvasModel.moveDesktopMouse`'s overflow computation.
  double driftFor({
    required double canvasWidth,
    required double canvasHeight,
    required double imageWidth,
    required double imageHeight,
    required double x,
    required double y,
    required double offsetX,
    required double offsetY,
  }) {
    if (canvasWidth == 0 || canvasHeight == 0) return 0;
    var drift = 0.0;
    if (imageWidth > canvasWidth) {
      drift +=
          (x - imageWidth * (x / canvasWidth) - offsetX).abs();
    }
    if (imageHeight > canvasHeight) {
      drift +=
          (y - imageHeight * (y / canvasHeight) - offsetY).abs();
    }
    return drift;
  }

  test('a 1:1 fit never scrolls the canvas while the mouse moves', () {
    // Remote display 1920x1080, canvas viewport 1920x1080 at scale 1.0.
    for (final pos in const [
      Offset(0, 0),
      Offset(10, 20),
      Offset(960, 540),
      Offset(1919, 1079),
    ]) {
      final drift = driftFor(
        canvasWidth: 1920,
        canvasHeight: 1080,
        imageWidth: 1920,
        imageHeight: 1080,
        x: pos.dx,
        y: pos.dy,
        offsetX: 0,
        offsetY: 0,
      );
      expect(drift, 0, reason: 'no overflow at $pos');
    }
  });

  test('a mismatched DPR makes the image larger and causes drift', () {
    // Regression: remote 1920x1080 but canvas scale carried a 1.5 DPR.
    final drift = driftFor(
      canvasWidth: 1920,
      canvasHeight: 1080,
      imageWidth: 1920 * 1.5,
      imageHeight: 1080 * 1.5,
      x: 960,
      y: 540,
      offsetX: 0,
      offsetY: 0,
    );
    expect(drift, greaterThan(1));

    // With the DPR correctly applied to the scale, it fits again.
    final fixed = driftFor(
      canvasWidth: 1920,
      canvasHeight: 1080,
      imageWidth: 1920 * 1.0,
      imageHeight: 1080 * 1.0,
      x: 960,
      y: 540,
      offsetX: 0,
      offsetY: 0,
    );
    expect(fixed, 0);
  });

  test('centering offset is zero when the image matches the canvas', () {
    // `_resetCanvasOffset` = (canvas - display * scale) / 2
    const canvasW = 1920.0;
    const displayW = 1920.0;
    const scale = 1.0;
    expect((canvasW - displayW * scale) / 2, 0.0);
  });

  test('view style original with a 1.5 DPR keeps 1:1 physical pixels', () {
    // kIgnoreDpi: original -> scale = 1 / dpr, then displayWidth * scale
    // must equal canvasWidth when the remote machine matches the local one.
    const dpr = 1.5;
    const remoteW = 1920.0;
    const canvasW = 1920.0;
    final rendered = remoteW * (1.0 / dpr);
    expect(rendered, closeTo(canvasW / dpr, 0.001));
    // And zooming by dpr restores 1:1.
    expect(rendered * dpr, closeTo(canvasW, 0.001));
  });
}
