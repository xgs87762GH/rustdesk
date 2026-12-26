import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';

/// A slim overlay shown when the controlled side sits on the lock/logon
/// screen. Offers a one-tap Ctrl+Alt+Del to raise the secure logon UI.
///
/// Shared by the mobile and desktop remote pages; the page decides where to
/// place it (top of the canvas on mobile, top of the viewport on desktop).
class LockScreenBanner extends StatelessWidget {
  const LockScreenBanner({Key? key, required this.ffi}) : super(key: key);

  final FFI ffi;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final pi = ffi.ffiModel.pi;
      if (!pi.isLogonScreen.value) {
        return const SizedBox.shrink();
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Icon(Icons.lock_outline, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                translate('Remote computer is locked'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => bind.sessionCtrlAltDel(sessionId: ffi.sessionId),
              child: Text(translate('Insert Ctrl + Alt + Del')),
            ),
          ],
        ),
      );
    });
  }
}
