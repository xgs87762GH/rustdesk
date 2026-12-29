import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../common.dart';
import '../../../models/model.dart';
import '../../../models/platform_model.dart';

/// Mobile remote-control "lock screen" overlay, aligned to the mobile UU
/// prototype: big clock + date + "点击以使用指纹解锁电脑" pill drawn over the
/// remote canvas while the controlled side sits on its lock / logon screen.
///
/// The vertical tool bar (操作 / 键盘 / 显示桌面 / 展示所有窗口) is rendered by
/// [RemoteToolsBar] on top of this overlay.
class UuiRemoteLockOverlay extends StatefulWidget {
  const UuiRemoteLockOverlay({Key? key, required this.ffi}) : super(key: key);

  final FFI ffi;

  @override
  State<UuiRemoteLockOverlay> createState() => _UuiRemoteLockOverlayState();
}

class _UuiRemoteLockOverlayState extends State<UuiRemoteLockOverlay> {
  Timer? _ticker;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _unlock() {
    bind.sessionCtrlAltDel(sessionId: widget.ffi.sessionId);
    showToast(translate('Sent Ctrl + Alt + Del to the remote computer'));
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final pi = widget.ffi.ffiModel.pi;
      if (!pi.isLogonScreen.value) return const SizedBox.shrink();
      return _buildLock(context);
    });
  }

  Widget _buildLock(BuildContext context) {
    final now = _now;
    final time = _fmtClock(now);
    final date = _formatDate(now);
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withOpacity(0.45),
                    Colors.black.withOpacity(0.15),
                    Colors.black.withOpacity(0.55),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  time,
                  style: const TextStyle(
                    fontSize: 64,
                    fontWeight: FontWeight.w300,
                    color: Colors.white,
                    shadows: [Shadow(color: Colors.black45, blurRadius: 12)],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  date,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white.withOpacity(0.9),
                    shadows: const [
                      Shadow(color: Colors.black38, blurRadius: 8)
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.35),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_outline_rounded,
                          size: 13, color: Colors.white),
                      const SizedBox(width: 5),
                      Text(translate('Remote computer is locked'),
                          style: const TextStyle(
                              fontSize: 11, color: Colors.white)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: const Alignment(0, 0.42),
          child: Material(
            color: Colors.white.withOpacity(0.92),
            borderRadius: BorderRadius.circular(24),
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: _unlock,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.fingerprint_rounded,
                        size: 20, color: Color(0xFF2B6FF7)),
                    const SizedBox(width: 6),
                    Text(
                      translate('Tap to unlock the computer with fingerprint'),
                      style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF2B6FF7)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _fmtClock(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}';
  }

  String _formatDate(DateTime now) {
    final lang = bind.mainGetLocalOption(key: 'lang');
    if (lang.startsWith('zh') || lang.isEmpty) {
      const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
      return '${now.month}月${now.day}日, 星期${weekdays[now.weekday - 1]}';
    }
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    const weekdays = [
      'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday',
      'Sunday'
    ];
    return '${months[now.month - 1]} ${now.day}, ${weekdays[now.weekday - 1]}';
  }
}
