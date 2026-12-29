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

import '../../common.dart';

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
    return ValueListenableBuilder<UuiDesktopView>(
      valueListenable: uuiDesktopView,
      builder: (context, view, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UuiTitleBar(
            title: uuiDesktopViewTitle(view),
            onMore: () {
              final box = context.findRenderObject() as RenderBox?;
              // macOS has no custom window buttons, so the "More" icon sits
              // much closer to the right edge than on Windows / Linux.
              final anchor = box?.localToGlobal(
                      Offset(box.size.width - (isMacOS ? 44 : 130), 34)) ??
                  Offset.zero;
              uuiShowMainMore(context, anchor);
            },
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const UuiSidebar(),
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
      ),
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
    switch (request) {
      case 'Safety':
        return SettingsTabKey.safety;
      case 'General':
        return SettingsTabKey.general;
      case 'Network':
        return SettingsTabKey.network;
      case 'Display':
        return SettingsTabKey.display;
      case 'Printer':
        return SettingsTabKey.printer;
      case 'About':
        return SettingsTabKey.about;
      case 'Account':
        return SettingsTabKey.account;
      default:
        return DesktopSettingPage.tabKeys.isEmpty
            ? SettingsTabKey.general
            : DesktopSettingPage.tabKeys.first;
    }
  }
}
