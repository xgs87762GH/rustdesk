import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/uui/navigation.dart';
import 'package:flutter_hbb/desktop/uui/settings_tabs.dart';
import 'package:flutter_hbb/desktop/uui/uui_desktop_shell.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:window_manager/window_manager.dart';

import '../../common/shared_state.dart';

/// Desktop main window entry.
///
/// Uses the fresh desktop-only UU shell ([UuiDesktopShell]) with a fixed
/// sidebar and bottom service status bar. The legacy tab bar is no longer
/// rendered; [DesktopTabController] is still registered so core helpers such
/// as `isInHomePage()` and `closeBy()` keep working.
class DesktopTabPage extends StatefulWidget {
  const DesktopTabPage({Key? key}) : super(key: key);

  @override
  State<DesktopTabPage> createState() => _DesktopTabPageState();

  static void onAddSetting({SettingsTabKey? initialPage}) {
    try {
      // Opening settings without an explicit tab lands on the first tab,
      // which is "Account" per the UU prototype.
      final page = initialPage ??
          (DesktopSettingPage.tabKeys.isEmpty
              ? SettingsTabKey.general
              : DesktopSettingPage.tabKeys.first);
      uuiSettingsTabRequest.value = DesktopSettingPage.uuiSettingsRequest(page);
      uuiDesktopView.value = UuiDesktopView.settings;
    } catch (e) {
      debugPrintStack(label: '$e');
    }
  }
}

class _DesktopTabPageState extends State<DesktopTabPage> {
  final tabController = DesktopTabController(tabType: DesktopTabType.main);

  _DesktopTabPageState() {
    RemoteCountState.init();
    Get.put<DesktopTabController>(tabController);
    tabController.add(TabInfo(
        key: kTabLabelHomePage,
        label: kTabLabelHomePage,
        selectedIcon: Icons.home_sharp,
        unselectedIcon: Icons.home_outlined,
        closable: false,
        page: const UuiDesktopShell()));
    if (bind.isIncomingOnly()) {
      tabController.onSelected = (key) {
        if (key == kTabLabelHomePage) {
          windowManager.setSize(getIncomingOnlyHomeSize());
          setResizable(false);
        } else {
          windowManager.setSize(getIncomingOnlySettingsSize());
          setResizable(true);
        }
      };
    }
  }

  @override
  void dispose() {
    Get.delete<DesktopTabController>();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shell = Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: const UuiDesktopShell(),
    );
    return isMacOS || kUseCompatibleUiMode
        ? shell
        : Obx(
            () => DragToResizeArea(
              resizeEdgeSize: stateGlobal.resizeEdgeSize.value,
              enableResizeEdges: windowManagerEnableResizeEdges,
              child: shell,
            ),
          );
  }
}
