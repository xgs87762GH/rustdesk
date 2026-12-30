import 'package:flutter/material.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:provider/provider.dart';

import '../../common.dart';
import '../uui/navigation.dart';
import '../uui/pages/uui_devices_page.dart';
import 'home_page.dart';

/// "Devices" tab of the mobile home. The legacy connection UI was replaced by
/// [UuiDevicesPage]; this class is only a thin [PageShape] shell that keeps the
/// tab registration and the app-bar actions hook.
class ConnectionPage extends StatelessWidget implements PageShape {
  ConnectionPage({Key? key, this.appBarActions = const []}) : super(key: key);

  @override
  final Icon icon = const Icon(Icons.devices_rounded);

  @override
  final String title = translate("Devices");

  @override
  final List<Widget> appBarActions;

  @override
  UuiMobileTab? get tabId => UuiMobileTab.devices;

  @override
  Widget build(BuildContext context) {
    Provider.of<FfiModel>(context);
    return UuiDevicesPage();
  }
}
