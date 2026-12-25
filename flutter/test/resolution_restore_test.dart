import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_test/flutter_test.dart';

/// Guards the requirement "退出远程控制后，恢复被控方原来的分辨率": adaptive fit
/// ("match local screen") and manual picks change the controlled display, so
/// the original mode reported by the peer (`original_resolution`) must be
/// restored before the session is closed.
void main() {
  test('restores the original resolution when the peer was resized', () {
    final r = resolutionToRestore(
      currentWidth: 1920,
      currentHeight: 1080,
      originalWidth: 2560,
      originalHeight: 1440,
      originalSet: true,
      isVirtualDisplay: false,
    );
    expect(r, isNotNull);
    expect(r!.width, 2560);
    expect(r.height, 1440);
  });

  test('nothing to restore when already at the original resolution', () {
    expect(
      resolutionToRestore(
        currentWidth: 2560,
        currentHeight: 1440,
        originalWidth: 2560,
        originalHeight: 1440,
        originalSet: true,
        isVirtualDisplay: false,
      ),
      isNull,
    );
  });

  test('rounding differences of a couple of pixels do not trigger a switch',
      () {
    expect(
      resolutionToRestore(
        currentWidth: 2559,
        currentHeight: 1441,
        originalWidth: 2560,
        originalHeight: 1440,
        originalSet: true,
        isVirtualDisplay: false,
      ),
      isNull,
    );
  });

  test('virtual displays and missing original info are skipped', () {
    expect(
      resolutionToRestore(
        currentWidth: 1920,
        currentHeight: 1080,
        originalWidth: 0,
        originalHeight: 0,
        originalSet: true,
        isVirtualDisplay: true,
      ),
      isNull,
    );
    expect(
      resolutionToRestore(
        currentWidth: 1920,
        currentHeight: 1080,
        originalWidth: -1,
        originalHeight: -1,
        originalSet: false,
        isVirtualDisplay: false,
      ),
      isNull,
    );
  });
}
