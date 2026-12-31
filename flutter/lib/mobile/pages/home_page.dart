import 'package:flutter/material.dart';
import 'package:flutter_hbb/mobile/uui/navigation.dart';
import 'package:flutter_hbb/mobile/uui/pages/uui_assist_page.dart';
import 'package:flutter_hbb/mobile/uui/pages/uui_service_page.dart';
import 'package:flutter_hbb/mobile/pages/settings_page.dart';
import 'package:flutter_hbb/web/settings_page.dart';
import 'package:get/get.dart';
import '../../common.dart';
import '../../models/platform_model.dart';
import '../../models/state_model.dart';
import 'connection_page.dart';

abstract class PageShape extends Widget {
  final String title = "";
  final Widget icon = Icon(null);
  final List<Widget> appBarActions = [];

  /// Stable tab identifier used by programmatic tab navigation
  /// (`uuiMobileGoTab`). Null for pages outside the mobile UUI tab set.
  UuiMobileTab? get tabId => null;
}

class HomePage extends StatefulWidget {
  static final homeKey = GlobalKey<HomePageState>();

  HomePage() : super(key: homeKey);

  @override
  HomePageState createState() => HomePageState();
}

class HomePageState extends State<HomePage> {
  var _selectedIndex = 0;
  int get selectedIndex => _selectedIndex;
  final List<PageShape> _pages = [];
  List<PageShape> get pagesForNavigation => List.unmodifiable(_pages);

  void selectTab(int index) {
    if (index < 0 || index >= _pages.length || !mounted) return;
    if (index != _selectedIndex) {
      _onTabChanged(_selectedIndex, index);
    }
    setState(() => _selectedIndex = index);
    _syncMobileTab(index);
  }

  /// Clears sub-page state owned by the tab being left, so switching bottom
  /// tabs via either `selectTab` or [uuiMobileGoTab] cannot leave a stale
  /// device-detail / settings-group overlay behind.
  void _onTabChanged(int oldIndex, int newIndex) {
    final leaving =
        oldIndex >= 0 && oldIndex < _pages.length ? _pages[oldIndex].tabId : null;
    final entering = newIndex >= 0 && newIndex < _pages.length
        ? _pages[newIndex].tabId
        : null;
    // Leave the service tab's 被控端 sub-page when switching tabs.
    uuiMobileBeControlled.value = false;
    // Device detail only belongs to the devices tab.
    if (entering != UuiMobileTab.devices) {
      uuiMobileDetailPeerId.value = null;
    }
    // Leave the settings sub-group when switching away from settings.
    if (leaving == UuiMobileTab.settings &&
        entering != UuiMobileTab.settings) {
      uuiMobileSettingsGroup.value = null;
    }
    // close chat overlay when entering the chat page
    if (isAndroid &&
        newIndex == _chatPageTabIndex &&
        _chatPageTabIndex >= 0) {
      gFFI.chatModel.hideChatIconOverlay();
      gFFI.chatModel.hideChatWindowOverlay();
      gFFI.chatModel.mobileClearClientUnread(
          gFFI.chatModel.currentKey.connId);
    }
  }

  /// Keeps the shared [uuiMobileTab] notifier in sync with the selected tab
  /// so both navigation paths agree on the current tab.
  void _syncMobileTab(int index) {
    if (index < 0 || index >= _pages.length) return;
    final tab = _pages[index].tabId;
    if (tab != null && uuiMobileTab.value != tab) {
      uuiMobileTab.value = tab;
    }
  }
  int _chatPageTabIndex = -1;
  bool get isChatPageCurrentTab => isAndroid
      ? _selectedIndex == _chatPageTabIndex
      : false; // change this when ios have chat page

  void refreshPages() {
    setState(() {
      initPages();
      // A configuration change can shrink the tab list; keep the index valid.
      if (_selectedIndex >= _pages.length) {
        _selectedIndex = _pages.length - 1;
      }
      if (_selectedIndex < 0) _selectedIndex = 0;
      _syncMobileTab(_selectedIndex);
    });
  }

  @override
  void initState() {
    super.initState();
    initPages();
    // The local ID is polled by [ServerModel] itself (see its 500ms timer), so
    // pages only need to listen to [ServerModel.serverId].
  }

  void initPages() {
    _pages.clear();
    if (!bind.isIncomingOnly()) {
      _pages.add(ConnectionPage(
        appBarActions: [],
      ));
    }
    // 协助（远程协助他人，出站发起）与「设备」同属出站能力，incoming-only
    // 部署下不显示；服务（被控端，入站）只有 Android 能提供屏幕捕获，且
    // outgoing-only 部署下不显示。
    if (!bind.isIncomingOnly()) {
      _chatPageTabIndex = -1;
      _pages.add(UuiAssistPage());
    }
    if (!bind.isOutgoingOnly() && isAndroid) {
      _pages.add(UuiServicePage());
    }
    _pages.add(SettingsPage());
  }

  /// Switches to the devices tab and selects the given peer tab
  /// (0 recent, 1 favorites, 2 discovered, 3 address book, 4 accessible).
  void openDevicesTab(int peerTab) {
    try {
      gFFI.peerTabModel.setCurrentTab(peerTab);
    } catch (_) {}
    final idx = _pages.indexWhere((p) => p is ConnectionPage);
    if (idx >= 0) {
      selectTab(idx);
    }
  }

  UuiMobileTab? get _currentTab => _selectedIndex >= 0 &&
          _selectedIndex < _pages.length
      ? _pages[_selectedIndex].tabId
      : null;

  /// Handles one level of the in-app back stack. Returns true when a
  /// sub-page or non-first tab consumed the back press.
  bool _handleBack() {
    if (uuiMobileBeControlled.value) {
      uuiMobileBeControlled.value = false;
      return true;
    }
    if (_currentTab == UuiMobileTab.devices &&
        uuiMobileDetailPeerId.value != null) {
      uuiMobileDetailPeerId.value = null;
      return true;
    }
    if (_currentTab == UuiMobileTab.settings &&
        uuiMobileSettingsGroup.value != null) {
      uuiMobileSettingsGroup.value = null;
      return true;
    }
    if (_selectedIndex != 0) {
      selectTab(0);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // PopScope (instead of the deprecated WillPopScope) keeps the system back
    // button in sync with every sub-page: be-controlled, device detail,
    // settings group and non-first tabs. Only the root tab lets the app pop.
    return ValueListenableBuilder<bool>(
      valueListenable: uuiMobileBeControlled,
      builder: (context, beControlled, _) => ValueListenableBuilder<String?>(
        valueListenable: uuiMobileDetailPeerId,
        builder: (context, detailId, _) => ValueListenableBuilder<String?>(
          valueListenable: uuiMobileSettingsGroup,
          builder: (context, settingsGroup, _) {
            final tab = _currentTab;
            final atRoot = !beControlled &&
                !(tab == UuiMobileTab.devices &&
                    detailId != null &&
                    detailId.isNotEmpty) &&
                !(tab == UuiMobileTab.settings && settingsGroup != null) &&
                _selectedIndex <= 0;
            return PopScope(
              canPop: atRoot,
              onPopInvokedWithResult: (didPop, result) {
                if (didPop) return;
                _handleBack();
              },
              child: _buildScaffold(context),
            );
          },
        ),
      ),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
          // backgroundColor: MyTheme.grayBg,
          appBar: null,
          bottomNavigationBar: BottomNavigationBar(
            key: navigationBarKey,
            backgroundColor: Theme.of(context).colorScheme.surface,
            elevation: 8,
            selectedFontSize: 12,
            unselectedFontSize: 12,
            items: _pages
                .map((page) =>
                    BottomNavigationBarItem(icon: page.icon, label: page.title))
                .toList(),
            currentIndex: _selectedIndex,
            type: BottomNavigationBarType.fixed,
            selectedItemColor: MyTheme.accent, //
            unselectedItemColor: MyTheme.darkGray,
            onTap: (index) => selectTab(index),
          ),
          body: SafeArea(
            top: true,
            bottom: false,
            child: _pages.elementAt(_selectedIndex),
          ),
        );
  }

  Widget appTitle() {
    final currentUser = gFFI.chatModel.currentUser;
    final currentKey = gFFI.chatModel.currentKey;
    if (isChatPageCurrentTab &&
        currentUser != null &&
        currentKey.peerId.isNotEmpty) {
      final connected =
          gFFI.serverModel.clients.any((e) => e.id == currentKey.connId);
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Tooltip(
            message: currentKey.isOut
                ? translate('Outgoing connection')
                : translate('Incoming connection'),
            child: Icon(
              currentKey.isOut
                  ? Icons.call_made_rounded
                  : Icons.call_received_rounded,
            ),
          ),
          Expanded(
            child: Center(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    "${currentUser.firstName}   ${currentUser.id}",
                  ),
                  if (connected)
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color.fromARGB(255, 133, 246, 199)),
                    ).marginSymmetric(horizontal: 2),
                ],
              ),
            ),
          ),
        ],
      );
    }
    return Text(bind.mainGetAppNameSync());
  }
}

class WebHomePage extends StatelessWidget {
  final connectionPage =
      ConnectionPage(appBarActions: <Widget>[const WebSettingsPage()]);

  @override
  Widget build(BuildContext context) {
    stateGlobal.isInMainPage = true;
    handleUnilink(context);
    return Scaffold(
      // backgroundColor: MyTheme.grayBg,
      appBar: AppBar(
        centerTitle: true,
        title: Text("${bind.mainGetAppNameSync()} ${translate('(Preview)')}"),
        actions: connectionPage.appBarActions,
      ),
      body: connectionPage,
    );
  }

  handleUnilink(BuildContext context) {
    if (webInitialLink.isEmpty) {
      return;
    }
    final link = webInitialLink;
    webInitialLink = '';
    final splitter = ["/#/", "/#", "#/", "#"];
    var fakelink = '';
    for (var s in splitter) {
      if (link.contains(s)) {
        var list = link.split(s);
        if (list.length < 2 || list[1].isEmpty) {
          return;
        }
        list.removeAt(0);
        fakelink = "rustdesk://${list.join(s)}";
        break;
      }
    }
    if (fakelink.isEmpty) {
      return;
    }
    final uri = Uri.tryParse(fakelink);
    if (uri == null) {
      return;
    }
    final args = urlLinkToCmdArgs(uri);
    if (args == null || args.isEmpty) {
      return;
    }
    bool isFileTransfer = false;
    bool isViewCamera = false;
    bool isTerminal = false;
    String? id;
    String? password;
    var loginMethod = '';
    for (int i = 0; i < args.length; i++) {
      switch (args[i]) {
        case '--connect':
        case '--play':
          id = args[i + 1];
          i++;
          break;
        case '--file-transfer':
          isFileTransfer = true;
          id = args[i + 1];
          i++;
          break;
        case '--view-camera':
          isViewCamera = true;
          id = args[i + 1];
          i++;
          break;
        case '--terminal':
          isTerminal = true;
          id = args[i + 1];
          i++;
          break;
        case '--terminal-admin':
          setEnvTerminalAdmin();
          isTerminal = true;
          id = args[i + 1];
          i++;
          break;
        case '--password':
          password = args[i + 1];
          i++;
          break;
        case '--request-approval':
          loginMethod = 'request-approval';
          break;
        default:
          break;
      }
    }
    if (id != null) {
      connect(context, id, 
        isFileTransfer: isFileTransfer, 
        isViewCamera: isViewCamera, 
        isTerminal: isTerminal,
        loginMethod: loginMethod,
        password: password);
    }
  }
}
