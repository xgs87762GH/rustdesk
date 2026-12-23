import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/connection_page.dart';
import 'package:flutter_hbb/desktop/widgets/uu_home_widgets.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _TestClient extends Fake implements RustdeskImpl {
  @override
  bool isOutgoingOnly({dynamic hint}) => true;
  @override
  bool isIncomingOnly({dynamic hint}) => false;
  @override
  bool isDisableAb({dynamic hint}) => true;
  @override
  bool isDisableGroupPanel({dynamic hint}) => true;
  @override
  bool isDisableSettings({dynamic hint}) => false;
  @override
  bool mainIsOptionFixed({required String key, dynamic hint}) => false;
  @override
  String mainGetBuildinOption({required String key, dynamic hint}) => '';
  @override
  String mainGetLocalOption({required String key, dynamic hint}) => '';
  @override
  String getLocalFlutterOption({required String k, dynamic hint}) =>
      k == kOptionPeerTabVisible ? '[false,false,false,false,false]' : '';
  @override
  Future<void> setLocalFlutterOption(
      {required String k, required String v, dynamic hint}) async {}
  @override
  String translate(
      {required String name, required String locale, dynamic hint}) {
    const visible = {
      'Devices',
      'Connect with an ID or choose a device below',
      'Transfer file',
      'View camera',
      'Terminal',
      'TCP tunneling',
      'Remote Desktop',
      'Quick Connect',
      'Enter a remote ID to start a remote session',
      'Connect',
      'Local device',
      'ID',
      'One-time Password',
      'Copy',
      'Change Password',
    };
    return visible.contains(name) ? name : name;
  }
  @override
  Future<String> mainGetLastRemoteId({dynamic hint}) async => '';
  @override
  Future<void> mainLoadRecentPeers({dynamic hint}) async {}
  @override
  Future<void> mainLoadLanPeers({dynamic hint}) async {}
}

Future<void> _pumpConnectionPage(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    theme: MyTheme.lightTheme,
    home: ChangeNotifierProvider.value(
      value: gFFI.peerTabModel,
      child: const Scaffold(body: ConnectionPage()),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('connection page adapts to desktop, narrow desktop and mobile widths',
      (tester) async {
    isTest = true;
    platformFFI.setBindingForTesting(_TestClient());
    await initGlobalFFI();
    for (final size in const [Size(1440, 900), Size(700, 800), Size(390, 844)]) {
      await _pumpConnectionPage(tester, size);
      expect(tester.takeException(), isNull,
          reason: 'layout overflow at ${size.width}x${size.height}');
      expect(find.byType(ConnectionPage), findsOneWidget);
      expect(find.byType(RawAutocomplete<Peer>), findsOneWidget);
      expect(find.byType(UuHeroPreview), findsOneWidget);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('local info card updates ID and password reactively', (tester) async {
    isTest = true;
    platformFFI.setBindingForTesting(_TestClient());
    await initGlobalFFI();
    await tester.pumpWidget(MaterialApp(
      theme: MyTheme.lightTheme,
      home: ChangeNotifierProvider.value(
        value: gFFI.serverModel,
        child: const Scaffold(body: UuLocalInfoCard()),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Local device'), findsOneWidget);
    expect(tester.takeException(), isNull);

    gFFI.serverModel.serverId.text = '123 456 789';
    gFFI.serverModel.serverPasswd.text = 'abc123';
    await tester.pump();
    expect(find.text('123 456 789'), findsOneWidget);
    expect(find.text('abc123'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
