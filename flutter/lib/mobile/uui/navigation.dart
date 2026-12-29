import 'package:flutter/foundation.dart';

/// Mobile-only bottom navigation tabs, aligned to the mobile prototype:
/// 设备 / 协助 / 服务 / 设置.
///
/// This is intentionally independent from [UuiDesktopView]: desktop and mobile
/// are two separate UI code sets and never share navigation state.
enum UuiMobileTab {
  devices,
  assist,
  service,
  settings,
}

/// Currently selected mobile tab (mirrors HomePageState.selectedIndex).
final ValueNotifier<UuiMobileTab> uuiMobileTab =
    ValueNotifier(UuiMobileTab.devices);

/// Non-null when the devices tab is showing the device detail sub-page.
/// The value is the peer id being inspected.
final ValueNotifier<String?> uuiMobileDetailPeerId =
    ValueNotifier<String?>(null);

/// True when the service tab is showing the "被控端" sub-page
/// (待机 / 请求 / 被控中 / 后台, aligned to the mobile prototype).
final ValueNotifier<bool> uuiMobileBeControlled = ValueNotifier<bool>(false);
