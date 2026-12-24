import 'dart:convert';

import '../common.dart';
import 'platform_model.dart';

/// LocalConfig key holding the modifier-key mapping JSON. Mirrors
/// `keyboard::keymap::LOCAL_CONFIG_KEY` on the Rust side.
const kKeymapLocalConfigKey = 'keyboard-keymap';

const kKeymapPresetNone = 'none';
const kKeymapPresetSwapCtrlMeta = 'swap_ctrl_meta';
const kKeymapPresetCustom = 'custom';

/// Modifier keys that can be remapped, in display order.
const kKeymapModifierKeys = ['ctrl', 'alt', 'shift', 'meta'];

/// Parsed `keyboard-keymap` config. Malformed or missing input falls back to
/// the identity mapping (no remapping, local lock keys untouched).
class KeymapConfig {
  final String preset;
  final Map<String, String> custom;
  final bool syncLocalLockKeys;

  const KeymapConfig({
    required this.preset,
    required this.custom,
    required this.syncLocalLockKeys,
  });

  static const Map<String, String> _identity = {
    'ctrl': 'ctrl',
    'alt': 'alt',
    'shift': 'shift',
    'meta': 'meta',
  };

  static const KeymapConfig defaults = KeymapConfig(
    preset: kKeymapPresetNone,
    custom: _identity,
    syncLocalLockKeys: false,
  );

  static const _presets = [
    kKeymapPresetNone,
    kKeymapPresetSwapCtrlMeta,
    kKeymapPresetCustom,
  ];

  static KeymapConfig parse(String raw) {
    if (raw.isEmpty) return defaults;
    try {
      final parsed = jsonDecode(raw) as Map<String, dynamic>;
      final preset = parsed['preset'] is String &&
              _presets.contains(parsed['preset'])
          ? parsed['preset'] as String
          : kKeymapPresetNone;
      final custom = Map<String, String>.from(_identity);
      final customRaw = parsed['custom'];
      if (customRaw is Map) {
        for (final source in kKeymapModifierKeys) {
          final target = customRaw[source];
          if (target is String && kKeymapModifierKeys.contains(target)) {
            custom[source] = target;
          }
        }
      }
      return KeymapConfig(
        preset: preset,
        custom: Map.unmodifiable(custom),
        syncLocalLockKeys: parsed['sync_local_lock_keys'] == true,
      );
    } catch (_) {
      return defaults;
    }
  }

  Map<String, dynamic> toJson() => {
        'preset': preset,
        'custom': custom,
        'sync_local_lock_keys': syncLocalLockKeys,
      };

  KeymapConfig copyWith({
    String? preset,
    Map<String, String>? custom,
    bool? syncLocalLockKeys,
  }) =>
      KeymapConfig(
        preset: preset ?? this.preset,
        custom: custom ?? this.custom,
        syncLocalLockKeys: syncLocalLockKeys ?? this.syncLocalLockKeys,
      );
}

/// Cached view of the stored keymap config, mirroring [ShortcutModel]: one
/// LocalConfig read per change instead of per key press. Rust caches the
/// config too and reloads it through `mainReloadKeyboardShortcuts`.
class KeymapModel {
  static String _raw = '';
  static KeymapConfig _config = KeymapConfig.defaults;

  static KeymapConfig config() {
    final raw = bind.mainGetLocalOption(key: kKeymapLocalConfigKey);
    if (raw != _raw) {
      _raw = raw;
      _config = KeymapConfig.parse(raw);
    }
    return _config;
  }

  static bool syncLocalLockKeys() => config().syncLocalLockKeys;

  /// True when the active mapping swaps Ctrl and Meta, i.e. the legacy
  /// "swap control-command key" behaviour. The Flutter shortcut guard needs
  /// this to pick the right key for its menu-neutralising tap on Windows.
  static bool swapsCtrlAndMeta() {
    final cfg = config();
    if (cfg.preset == kKeymapPresetSwapCtrlMeta) return true;
    if (cfg.preset != kKeymapPresetCustom) return false;
    return cfg.custom['ctrl'] == 'meta' && cfg.custom['meta'] == 'ctrl';
  }

  static Future<void> _save(KeymapConfig config) async {
    _raw = jsonEncode(config.toJson());
    _config = config;
    await bind.mainSetLocalOption(
        key: kKeymapLocalConfigKey, value: _raw);
    bind.mainReloadKeyboardShortcuts();
  }

  static Future<void> setPreset(String preset) =>
      _save(config().copyWith(preset: preset));

  /// Updates one source modifier's target. Editing any mapping switches the
  /// preset to custom so the edit takes effect immediately.
  static Future<void> setCustomModifier(String source, String target) {
    final current = config();
    final custom = Map<String, String>.from(current.custom);
    custom[source] = target;
    return _save(current.copyWith(
      preset: kKeymapPresetCustom,
      custom: Map.unmodifiable(custom),
    ));
  }

  static Future<void> setSyncLocalLockKeys(bool value) =>
      _save(config().copyWith(syncLocalLockKeys: value));
}
