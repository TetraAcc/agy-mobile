import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

/// Reference-counted helper so Web disables the default browser right-click
/// menu only while the pointer is over a custom [AppContextMenuRegion], leaving
/// native right-click intact on text fields, terminals, and blank areas.
class _WebContextMenuGuard {
  static int _activeRegions = 0;

  static void enter() {
    if (!kIsWeb) return;
    _activeRegions++;
    if (_activeRegions == 1) {
      unawaited(BrowserContextMenu.disableContextMenu());
    }
  }

  static void exit() {
    if (!kIsWeb) return;
    if (_activeRegions <= 0) return;
    _activeRegions--;
    if (_activeRegions == 0) {
      unawaited(BrowserContextMenu.enableContextMenu());
    }
  }
}

/// Wraps [child] so mouse right-click (secondary tap) opens a custom context
/// menu at the pointer's global position across Web, desktop, and Android
/// tablets with an external mouse or trackpad.
class AppContextMenuRegion extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final void Function(Offset globalPosition) onOpenMenu;

  const AppContextMenuRegion({
    super.key,
    required this.child,
    required this.onOpenMenu,
    this.enabled = true,
  });

  @override
  State<AppContextMenuRegion> createState() => _AppContextMenuRegionState();
}

class _AppContextMenuRegionState extends State<AppContextMenuRegion> {
  bool _entered = false;

  void _setEntered(bool value) {
    if (_entered == value) return;
    _entered = value;
    if (value) {
      _WebContextMenuGuard.enter();
    } else {
      _WebContextMenuGuard.exit();
    }
  }

  @override
  void didUpdateWidget(covariant AppContextMenuRegion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _entered) {
      _setEntered(false);
    }
  }

  @override
  void dispose() {
    _setEntered(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return MouseRegion(
      opaque: false,
      onEnter: (_) => _setEntered(true),
      onExit: (_) => _setEntered(false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onSecondaryTapUp: (details) {
          HapticFeedback.selectionClick();
          widget.onOpenMenu(details.globalPosition);
        },
        child: widget.child,
      ),
    );
  }
}

/// Shows a themed floating popup menu anchored at [globalPosition].
Future<T?> showAppContextMenu<T>({
  required BuildContext context,
  required Offset globalPosition,
  required List<PopupMenuEntry<T>> items,
  required bool isDark,
  double minWidth = 172,
}) {
  if (items.isEmpty) return Future<T?>.value(null);
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  final overlaySize = overlay?.size ?? MediaQuery.sizeOf(context);
  final position = RelativeRect.fromRect(
    Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
    Offset.zero & overlaySize,
  );
  return showMenu<T>(
    context: context,
    position: position,
    items: items,
    elevation: 10,
    color: isDark ? AppColors.darkCard : AppColors.lightSurface,
    surfaceTintColor: Colors.transparent,
    constraints: BoxConstraints(minWidth: minWidth),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(
        color: isDark ? AppColors.darkBorderStrong : AppColors.lightBorderStrong,
        width: 0.9,
      ),
    ),
  );
}

PopupMenuItem<T> buildAppContextMenuItem<T>({
  required T value,
  required IconData icon,
  required String label,
  required bool isDark,
  bool isDanger = false,
  Color? iconColor,
}) {
  final defaultFg =
      isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
  final fg = isDanger ? AppColors.statusRed(isDark) : defaultFg;
  final ic = isDanger
      ? AppColors.statusRed(isDark)
      : (iconColor ??
          (isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary));
  return PopupMenuItem<T>(
    value: value,
    height: 36,
    child: Row(
      children: [
        Icon(icon, size: 16, color: ic),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: isDanger ? FontWeight.w600 : FontWeight.w500,
            color: fg,
          ),
        ),
      ],
    ),
  );
}
