import 'package:flutter/material.dart';
import 'package:flutter_hbb/mobile/uui/navigation.dart';
import 'package:flutter_hbb/mobile/pages/server_page.dart';
import 'package:flutter_hbb/mobile/uui/pages/uui_be_controlled_page.dart';

import '../../../common.dart';
import '../../pages/home_page.dart';

/// Mobile "服务" tab in the fresh mobile UUI set.
///
/// The tab renders the new [UuiBeControlledPage] directly as its root, so the
/// user only sees one service UI (the legacy [ServerPage] with its 3s ID poll
/// is no longer mounted from navigation). ID / password / permission / service
/// controls are all provided by the new page; `appBarActions` still reuses the
/// legacy overflow menu entries.
class UuiServicePage extends StatelessWidget implements PageShape {
  UuiServicePage({Key? key}) : super(key: key);

  @override
  final title = translate('Service');

  @override
  final icon = const Icon(Icons.miscellaneous_services_rounded);

  @override
  final List<Widget> appBarActions = ServerPage().appBarActions;

  @override
  UuiMobileTab? get tabId => UuiMobileTab.service;

  @override
  Widget build(BuildContext context) =>
      const UuiBeControlledPage(root: true);
}
