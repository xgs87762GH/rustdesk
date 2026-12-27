import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:provider/provider.dart';

/// A rounded surface used by the UU Remote style home page.
class UuCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;

  const UuCard({
    Key? key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.margin,
    this.color,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor.withOpacity(0.22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// A single quick action displayed in the preview card.
class UuQuickActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? badge;

  const UuQuickActionTile({
    Key? key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).textTheme.titleLarge?.color;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: color?.withOpacity(0.75)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: color?.withOpacity(0.9)),
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFF2B6FF7),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badge!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The device preview shown at the top of the connection page.
class UuHeroPreview extends StatelessWidget {
  final String title;
  final String platform;
  final bool? online;
  final String? statusSubtitle;
  final String actionLabel;
  final VoidCallback onAction;
  final bool compact;
  final VoidCallback? onMore;

  const UuHeroPreview({
    Key? key,
    required this.title,
    required this.actionLabel,
    required this.onAction,
    this.platform = '',
    this.online,
    this.statusSubtitle,
    this.onMore,
    this.compact = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final height = compact ? 190.0 : 240.0;
    final status = online == null
        ? null
        : Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: online! ? const Color(0xFF35C48B) : Colors.white54,
              shape: BoxShape.circle,
            ),
          );
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      child: Container(
        height: height,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1E5BC6), Color(0xFF4E95F4), Color(0xFF86B8FF)],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              left: -60,
              bottom: -120,
              child: _circle(240, 0.08),
            ),
            Positioned(
              right: -40,
              top: -70,
              child: _circle(210, 0.07),
            ),
            if (platform.isNotEmpty)
              Positioned(
                left: 14,
                top: 14,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white.withOpacity(0.18)),
                  ),
                  child: Text(
                    platform.toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            if (onMore != null)
              Positioned(
                right: 10,
                top: 8,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: onMore,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(Icons.more_vert,
                        color: Colors.white.withOpacity(0.85), size: 18),
                  ),
                ),
              ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: compact ? 48 : 56,
                    height: compact ? 48 : 56,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.desktop_windows_rounded,
                      color: Colors.white,
                      size: compact ? 25 : 29,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 30),
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: compact ? 17 : 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (status != null) ...[
                    const SizedBox(height: 5),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        status,
                        const SizedBox(width: 5),
                        Text(
                          (translate(online! ? 'Online' : 'Offline')) +
                              ((statusSubtitle != null &&
                                      statusSubtitle!.isNotEmpty)
                                  ? ' · ${statusSubtitle!}'
                                  : ''),
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.85),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: onAction,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withOpacity(0.35)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            actionLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.arrow_forward_rounded,
                              color: Colors.white, size: 15),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _circle(double size, double opacity) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withOpacity(opacity),
      ),
    );
  }
}

/// Local ID and password card, shared by the sidebar and the main content.
class UuLocalInfoCard extends StatelessWidget {
  final bool dense;
  final bool showTitle;
  final EdgeInsetsGeometry margin;

  const UuLocalInfoCard({
    Key? key,
    this.dense = false,
    this.showTitle = true,
    this.margin = EdgeInsets.zero,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: gFFI.serverModel,
      child: Consumer<ServerModel>(builder: (context, model, _) {
        final theme = Theme.of(context);
        final textColor = theme.textTheme.titleLarge?.color;
        final showOneTime = model.approveMode != 'click' &&
            model.verificationMethod != kUsePermanentPassword;
        void copyId() {
          Clipboard.setData(ClipboardData(text: model.serverId.text));
          showToast(translate('Copied'));
        }

        void copyPassword() {
          if (showOneTime) {
            Clipboard.setData(ClipboardData(text: model.serverPasswd.text));
            showToast(translate('Copied'));
          }
        }

        Widget label(String key) => Text(
              translate(key),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: textColor?.withOpacity(0.5),
              ),
            );

        final iconConstraints =
            const BoxConstraints(minWidth: 28, minHeight: 28);
        return Container(
          margin: margin,
          padding: EdgeInsets.all(dense ? 12 : 14),
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.dividerColor.withOpacity(0.25)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showTitle)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    translate('Local device'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label('ID'),
                        const SizedBox(height: 4),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onDoubleTap: copyId,
                          child: ValueListenableBuilder<TextEditingValue>(
                            valueListenable: model.serverId,
                            builder: (context, value, _) => Text(
                              value.text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: dense ? 18 : 22,
                                fontWeight: FontWeight.w700,
                                color: textColor,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: translate('Copy'),
                    padding: EdgeInsets.zero,
                    constraints: iconConstraints,
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    color: textColor?.withOpacity(0.55),
                    onPressed: copyId,
                    icon: const Icon(Icons.copy_rounded),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Divider(height: 1, color: theme.dividerColor.withOpacity(0.25)),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label('One-time Password'),
                        const SizedBox(height: 2),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onDoubleTap: copyPassword,
                          child: ValueListenableBuilder<TextEditingValue>(
                            valueListenable: model.serverPasswd,
                            builder: (context, value, _) => Text(
                              value.text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: dense ? 15 : 17,
                                fontWeight: FontWeight.w600,
                                color: textColor,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (showOneTime)
                    IconButton(
                      tooltip: translate('Refresh Password'),
                      padding: EdgeInsets.zero,
                      constraints: iconConstraints,
                      visualDensity: VisualDensity.compact,
                      iconSize: 17,
                      color: textColor?.withOpacity(0.55),
                      onPressed: () => bind.mainUpdateTemporaryPassword(),
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  if (!bind.isDisableSettings())
                    IconButton(
                      tooltip: translate('Change Password'),
                      padding: EdgeInsets.zero,
                      constraints: iconConstraints,
                      visualDensity: VisualDensity.compact,
                      iconSize: 17,
                      color: textColor?.withOpacity(0.55),
                      onPressed: () => DesktopSettingPage.switch2page(
                          SettingsTabKey.safety),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                ],
              ),
            ],
          ),
        );
      }),
    );
  }
}
