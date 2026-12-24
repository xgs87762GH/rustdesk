import 'dart:convert';

import 'package:flutter_hbb/models/keymap_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('empty or malformed config falls back to identity', () {
    expect(KeymapConfig.parse('').preset, kKeymapPresetNone);
    expect(KeymapConfig.parse('{not json').preset, kKeymapPresetNone);
    final config = KeymapConfig.parse('');
    expect(config.syncLocalLockKeys, isFalse);
    expect(config.custom, {
      'ctrl': 'ctrl',
      'alt': 'alt',
      'shift': 'shift',
      'meta': 'meta',
    });
  });

  test('parses preset, custom mapping and sync flag', () {
    final raw = jsonEncode({
      'preset': 'custom',
      'custom': {'ctrl': 'meta', 'meta': 'ctrl', 'alt': 'bogus'},
      'sync_local_lock_keys': true,
    });
    final config = KeymapConfig.parse(raw);
    expect(config.preset, kKeymapPresetCustom);
    expect(config.syncLocalLockKeys, isTrue);
    expect(config.custom['ctrl'], 'meta');
    expect(config.custom['meta'], 'ctrl');
    // Invalid target keeps the identity mapping.
    expect(config.custom['alt'], 'alt');
    // Unknown preset falls back to none.
    expect(
      KeymapConfig.parse(jsonEncode({'preset': 'unknown'})).preset,
      kKeymapPresetNone,
    );
  });

  test('toJson round-trips through parse', () {
    final config = KeymapConfig.defaults.copyWith(
      preset: kKeymapPresetSwapCtrlMeta,
      syncLocalLockKeys: true,
    );
    final parsed = KeymapConfig.parse(jsonEncode(config.toJson()));
    expect(parsed.preset, kKeymapPresetSwapCtrlMeta);
    expect(parsed.syncLocalLockKeys, isTrue);
    expect(parsed.custom, config.custom);
  });
}
