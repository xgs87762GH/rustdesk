import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/uui/settings_tabs.dart';
import 'package:flutter_hbb/desktop/uui/theme.dart';

/// Searchable setting label -> category mapping.
const List<(String, SettingsTabKey)> _kSettingsSearchEntries = [
  ('Account', SettingsTabKey.account),
  ('Login', SettingsTabKey.account),
  ('Logout', SettingsTabKey.account),
  ('Theme', SettingsTabKey.general),
  ('Language', SettingsTabKey.general),
  ('Service', SettingsTabKey.general),
  ('Hardware Codec', SettingsTabKey.general),
  ('Enable hardware codec', SettingsTabKey.general),
  ('Audio Input Device', SettingsTabKey.general),
  ('Recording', SettingsTabKey.general),
  ('Automatically record incoming sessions', SettingsTabKey.general),
  ('Automatically record outgoing sessions', SettingsTabKey.general),
  ('Keyboard', SettingsTabKey.general),
  ('Send system shortcuts to remote', SettingsTabKey.general),
  ('Modifier key mapping', SettingsTabKey.general),
  ('Also toggle local lock keys', SettingsTabKey.general),
  ('Other', SettingsTabKey.general),
  ('Enable Unicode input', SettingsTabKey.general),
  ('Confirm before closing multiple tabs', SettingsTabKey.general),
  ('Adaptive bitrate', SettingsTabKey.general),
  ('Remove wallpaper during incoming sessions', SettingsTabKey.general),
  ('Open connection in new tab', SettingsTabKey.general),
  ('Reuse one connection for port forwarding', SettingsTabKey.general),
  ('Always use software rendering', SettingsTabKey.general),
  ('Use texture rendering', SettingsTabKey.general),
  ('Use D3D rendering', SettingsTabKey.general),
  ('Check for software update on startup', SettingsTabKey.general),
  ('Auto update', SettingsTabKey.general),
  ('Capture screen using DirectX', SettingsTabKey.general),
  ('Enable TCP hole punching', SettingsTabKey.general),
  ('Enable UDP hole punching', SettingsTabKey.general),
  ('Enable IPv6 P2P connection', SettingsTabKey.general),
  ('Enable WebRTC P2P connection', SettingsTabKey.general),
  ('Relay fallback delay in seconds', SettingsTabKey.general),
  ('Sync clipboard between sessions', SettingsTabKey.general),
  ('Show monitor switch button on the main toolbar', SettingsTabKey.general),
  ('Permissions', SettingsTabKey.safety),
  ('Enable keyboard/mouse', SettingsTabKey.safety),
  ('Enable remote printer', SettingsTabKey.safety),
  ('Enable clipboard', SettingsTabKey.safety),
  ('Enable file transfer', SettingsTabKey.safety),
  ('Enable audio', SettingsTabKey.safety),
  ('Enable camera', SettingsTabKey.safety),
  ('Enable terminal', SettingsTabKey.safety),
  ('Enable TCP tunneling', SettingsTabKey.safety),
  ('Enable remote restart', SettingsTabKey.safety),
  ('Enable recording session', SettingsTabKey.safety),
  ('Enable blocking user input', SettingsTabKey.safety),
  ('Enable privacy mode', SettingsTabKey.safety),
  ('Enable remote configuration modification', SettingsTabKey.safety),
  ('Password', SettingsTabKey.safety),
  ('One-time password length', SettingsTabKey.safety),
  ('Numeric one-time password', SettingsTabKey.safety),
  ('Set permanent password', SettingsTabKey.safety),
  ('2FA', SettingsTabKey.safety),
  ('Enable trusted devices', SettingsTabKey.safety),
  ('Manage trusted devices', SettingsTabKey.safety),
  ('ID', SettingsTabKey.safety),
  ('Change ID', SettingsTabKey.safety),
  ('Enable RDP session sharing', SettingsTabKey.safety),
  ('Deny LAN discovery', SettingsTabKey.safety),
  ('Enable direct IP access', SettingsTabKey.safety),
  ('Port', SettingsTabKey.safety),
  ('Use IP Whitelisting', SettingsTabKey.safety),
  ('Use ID whitelisting', SettingsTabKey.safety),
  ('auto_disconnect_option_tip', SettingsTabKey.safety),
  ('Timeout in minutes', SettingsTabKey.safety),
  ('Punching and Connection', SettingsTabKey.network),
  ('Disable UDP', SettingsTabKey.network),
  ('Use WebSocket', SettingsTabKey.network),
  ('ID/Relay Server', SettingsTabKey.network),
  ('Socks5/Http(s) Proxy', SettingsTabKey.network),
  ('Allow insecure TLS fallback', SettingsTabKey.network),
  ('Default View Style', SettingsTabKey.display),
  ('Default Scroll Style', SettingsTabKey.display),
  ('Default Image Quality', SettingsTabKey.display),
  ('Default trackpad speed', SettingsTabKey.display),
  ('Keyboard mode', SettingsTabKey.display),
  ('Default Codec', SettingsTabKey.display),
  ('Privacy mode', SettingsTabKey.display),
  ('New Session Defaults', SettingsTabKey.display),
  ('True color (4:4:4)', SettingsTabKey.display),
  ('Show remote cursor', SettingsTabKey.display),
  ('Show quality monitor', SettingsTabKey.display),
  ('Outgoing Print Jobs', SettingsTabKey.printer),
  ('Incoming Print Jobs', SettingsTabKey.printer),
  ('About RustDesk', SettingsTabKey.about),
  ('Version', SettingsTabKey.about),
  ('Build Date', SettingsTabKey.about),
  ('Fingerprint', SettingsTabKey.about),
  ('Privacy Statement', SettingsTabKey.about),
  ('Website', SettingsTabKey.about),
];

/// Cross-category settings search field. Typing filters the known setting
/// titles; selecting a result switches the active settings category.
class UuiSettingsSearch extends StatefulWidget {
  final ValueChanged<SettingsTabKey> onSelect;

  /// Categories that actually exist on this client / platform (i.e.
  /// [DesktopSettingPage.tabKeys]). Hits pointing at a hidden category (e.g.
  /// "Printer" on Linux, "Account" when disabled) would otherwise be listed
  /// but silently do nothing when selected.
  final List<SettingsTabKey>? availableTabs;

  const UuiSettingsSearch({
    Key? key,
    required this.onSelect,
    this.availableTabs,
  }) : super(key: key);

  @override
  State<UuiSettingsSearch> createState() => _UuiSettingsSearchState();
}

class _UuiSettingsSearchState extends State<UuiSettingsSearch> {
  TextEditingController? _fieldController;
  FocusNode? _fieldFocusNode;
  List<(String, SettingsTabKey)> _lastHits = const [];

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalKey);
  }

  /// Ctrl+K / ⌘+K focuses the settings search field (matches the hint icon).
  bool _handleGlobalKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.keyK) return false;
    final keyboard = HardwareKeyboard.instance;
    if (!keyboard.isControlPressed && !keyboard.isMetaPressed) return false;
    final node = _fieldFocusNode;
    if (node == null || node.context == null) return false;
    node.requestFocus();
    return true;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    _fieldController = null;
    _fieldFocusNode = null;
    super.dispose();
  }

  Iterable<(String, SettingsTabKey)> _options(TextEditingValue value) {
    final query = value.text.trim().toLowerCase();
    if (query.isEmpty) {
      _lastHits = const [];
      return const [];
    }
    final tabs = widget.availableTabs;
    final hits = _kSettingsSearchEntries
        .where((hit) =>
            (tabs == null || tabs.contains(hit.$2)) &&
            (hit.$1.toLowerCase().contains(query) ||
                translate(hit.$1).toLowerCase().contains(query) ||
                translate(uuiSettingsTabLabelKey(hit.$2))
                    .toLowerCase()
                    .contains(query)))
        .take(12)
        .toList();
    _lastHits = hits;
    return hits;
  }

  void _select((String, SettingsTabKey) hit) {
    widget.onSelect(hit.$2);
    _fieldController?.clear();
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      return Autocomplete<(String, SettingsTabKey)>(
        optionsBuilder: _options,
        displayStringForOption: (hit) => translate(hit.$1),
        onSelected: _select,
        fieldViewBuilder:
            (context, textEditingController, focusNode, onFieldSubmitted) {
          _fieldController = textEditingController;
          _fieldFocusNode = focusNode;
          return TextField(
            controller: textEditingController,
            focusNode: focusNode,
            onSubmitted: (v) {
              if (_lastHits.isNotEmpty) {
                _select(_lastHits.first);
              }
            },
            style: TextStyle(fontSize: 13.5, color: theme.text),
            decoration: uuiInputDecoration(
              context,
              hintText:
                  '${translate('Search')} · ${translate('Theme')} / ${translate('Password')} / ${translate('Network')}',
            ).copyWith(
              prefixIcon:
                  Icon(Icons.search_rounded, size: 18, color: theme.muted),
              prefixIconConstraints:
                  const BoxConstraints(minWidth: 40, minHeight: 40),
              suffixIcon: Tooltip(
                message: isMacOS ? '⌘K' : 'Ctrl+K',
                child: Icon(Icons.keyboard_command_key_rounded,
                    size: 16, color: theme.muted),
              ),
              suffixIconConstraints:
                  const BoxConstraints(minWidth: 40, minHeight: 40),
            ),
          );
        },
        optionsViewBuilder: (context, onSelected, options) {
          final hits = options.toList();
          return Align(
            alignment: Alignment.topLeft,
            child: Material(
              color: theme.panelBg,
              elevation: 12,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: width,
                constraints: const BoxConstraints(maxHeight: 320),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListView(
                  padding: const EdgeInsets.all(6),
                  shrinkWrap: true,
                  children: [
                    if (hits.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 16),
                        child: Text(
                          translate('Empty'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.5, color: theme.muted),
                        ),
                      )
                    else
                      for (final hit in hits)
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => onSelected(hit),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  translate(hit.$1),
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: theme.text),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  translate(uuiSettingsTabLabelKey(hit.$2)),
                                  style: TextStyle(
                                      fontSize: 11, color: theme.muted),
                                ),
                              ],
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    });
  }
}
