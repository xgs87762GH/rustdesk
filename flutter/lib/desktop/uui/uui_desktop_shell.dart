import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/uui/actions.dart';
import 'package:flutter_hbb/desktop/uui/navigation.dart';
import 'package:flutter_hbb/desktop/uui/settings_tabs.dart';
import 'package:flutter_hbb/desktop/uui/pages/uui_assist_page.dart';
import 'package:flutter_hbb/desktop/uui/pages/uui_device_list_page.dart';
import 'package:flutter_hbb/desktop/uui/pages/uui_home_page.dart';
import 'package:flutter_hbb/desktop/uui/service_state.dart';
import 'package:flutter_hbb/desktop/uui/sidebar.dart';
import 'package:flutter_hbb/desktop/uui/status_bar.dart';
import 'package:flutter_hbb/desktop/uui/theme.dart';
import 'package:flutter_hbb/desktop/uui/titlebar.dart';
import 'package:flutter_hbb/models/platform_model.dart';

/// Top-level desktop UI shell (desktop-only):
///
///   UuiTitleBar (34px)
///   ┌──────────────┬───────────────────────────────────┐
///   │ UuiSidebar   │ current UuiDesktopView content     │
///   │ 196px fixed  │                                   │
///   └──────────────┴───────────────────────────────────┘
///   UuiStatusBar (34px)
///
/// The sidebar never collapses to an icon rail or a bottom navigation bar —
/// "开始协助" is always visible in the sidebar, and shrinking the window never
/// changes the navigation pattern.
class UuiDesktopShell extends StatefulWidget {
  const UuiDesktopShell({Key? key}) : super(key: key);

  @override
  State<UuiDesktopShell> createState() => _UuiDesktopShellState();
}

class _UuiDesktopShellState extends State<UuiDesktopShell> {
  Timer? _serviceSync;

  @override
  void initState() {
    super.initState();
    _serviceSync = uuiStartServiceSync();
  }

  @override
  void dispose() {
    _serviceSync?.cancel();
    uuiDisposeServiceState();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    final incomingOnly = bind.isIncomingOnly();
    return ValueListenableBuilder<UuiDesktopView>(
      valueListenable: uuiDesktopView,
      builder: (context, rawView, _) {
        // Incoming-only deployments reject every outgoing connection, so the
        // remote-device views are unreachable: everything except settings
        // falls back to the local-info ("Start assist") view.
        final view =
            incomingOnly && rawView != UuiDesktopView.settings
                ? UuiDesktopView.assist
                : rawView;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UuiTitleBar(
              title: uuiDesktopViewTitle(view),
              onMore: (anchorContext) => uuiShowMainMore(anchorContext),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  UuiSidebar(incomingOnly: incomingOnly),
                  Expanded(
                    child: Container(
                      color: theme.panelBg,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: _content(view)),
                          const UuiStatusBar(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _content(UuiDesktopView view) {
    switch (view) {
      case UuiDesktopView.home:
        return const UuiHomePage();
      case UuiDesktopView.assist:
        return const UuiAssistPage();
      case UuiDesktopView.settings:
        return ValueListenableBuilder<String>(
          valueListenable: uuiSettingsTabRequest,
          builder: (context, request, _) => DesktopSettingPage(
            key: ValueKey('uui-settings-$request'),
            initialTabkey: _settingsTabFor(request),
          ),
        );
      default:
        return UuiDeviceListPage(view: view);
    }
  }

  SettingsTabKey _settingsTabFor(String request) {
    // Deep links are only offered for tabs that exist, but resolve defensively
    // too: a request for a hidden tab (e.g. Network under
    // `hide-network-settings`) must land on the first available tab instead of
    // a tab that was filtered out of `tabKeys`.
    final available = DesktopSettingPage.tabKeys;
    final fallback =
        available.isEmpty ? SettingsTabKey.general : available.first;
    SettingsTabKey resolve(SettingsTabKey key) =>
        available.contains(key) ? key : fallback;
    switch (request) {
      case 'Safety':
        return resolve(SettingsTabKey.safety);
      case 'General':
        return resolve(SettingsTabKey.general);
      case 'Network':
        return resolve(SettingsTabKey.network);
      case 'Display':
        return resolve(SettingsTabKey.display);
      case 'Printer':
        return resolve(SettingsTabKey.printer);
      case 'About':
        return resolve(SettingsTabKey.about);
      case 'Account':
        return resolve(SettingsTabKey.account);
      default:
        return fallback;
    }
  }
}
