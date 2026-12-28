import 'package:flutter/material.dart';
import 'package:flutter_hbb/mobile/pages/server_page.dart';

import '../../../common.dart';
import '../../pages/home_page.dart';

/// Mobile "服务" tab in the fresh mobile UUI set.
///
/// The controlled-endpoint functional widgets (ServerInfo / ConnectionManager /
/// PermissionChecker / ID & password dialogs) live in [ServerPage] and are
/// reused here so no service capability is lost; this adapter keeps the
/// mobile UUI folder as the single place wired from [HomePage].
class UuiServicePage extends StatelessWidget implements PageShape {
  UuiServicePage({Key? key}) : super(key: key);

  @override
  final title = translate('Service');

  @override
  final icon = const Icon(Icons.miscellaneous_services_rounded);

  @override
  final List<Widget> appBarActions = ServerPage().appBarActions;

  @override
  Widget build(BuildContext context) => ServerPage();
}
