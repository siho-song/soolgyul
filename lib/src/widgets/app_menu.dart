import 'package:cupertino_native_better/cupertino_native_better.dart';
// ignore: implementation_imports
import 'package:cupertino_native_better/utils/native_context_menu.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../design/app_tokens.dart';
import '../design/app_typography.dart';
import 'app_choice_popup.dart' show appNativeDialogs;
import 'app_glass.dart';

/// One row of a menu from [showAppMenu]. [itemKey] lets a test find the row
/// (default `choice-<label>`).
@immutable
class AppMenuItem<T> {
  const AppMenuItem({
    required this.label,
    required this.value,
    this.destructive = false,
    this.itemKey,
  });

  final String label;
  final T value;
  final bool destructive;
  final Key? itemKey;
}

/// Where [context]'s widget is on the screen: the anchor of a menu. Give the
/// context of the button itself.
Rect anchorRectOf(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

const _menuWidth = 220.0;
const _rowHeight = 48.0;
const _gap = 6.0;
const _edge = 8.0;
const _firstNativeIos = 18;

bool get _native =>
    appNativeDialogs &&
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.iOS &&
    (PlatformVersion.iosVersion ?? 0) >= _firstNativeIos;

/// Drops a menu of plain rows under [anchor] (the button's rectangle, see
/// [anchorRectOf]) and gives the value of the row tapped, or null when it
/// is closed with a tap outside.
///
/// An iPhone gets the system's pull-down menu, which has its own animation;
/// elsewhere a glass card under the button, its right edge on the button's,
/// grows from the button's corner. A destructive row is red.
Future<T?> showAppMenu<T>(
  BuildContext context, {
  required Rect anchor,
  required List<AppMenuItem<T>> items,
}) async {
  if (_native) {
    try {
      final path = await showNativeContextMenu(
        context,
        items: <CNPopupMenuEntry>[
          for (final item in items)
            CNPopupMenuItem(label: item.label, isDestructive: item.destructive),
        ],
        globalPosition: anchor.center,
      );
      return path == null || path.isEmpty ? null : items[path.first].value;
    } catch (_) {
      // The native menu could not be shown: draw ours instead.
    }
  }
  if (!context.mounted) return null;
  final screen = MediaQuery.sizeOf(context);
  final below =
      anchor.bottom + _gap + items.length * _rowHeight < screen.height - _edge;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '닫기',
    barrierColor: Colors.transparent,
    transitionDuration: AppMenu.duration,
    pageBuilder: (context, animation, _) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      final alignment = below ? Alignment.topRight : Alignment.bottomRight;
      return Stack(
        children: <Widget>[
          Positioned(
            right: (screen.width - anchor.right).clamp(_edge, screen.width),
            top: below ? anchor.bottom + _gap : null,
            bottom: below ? null : screen.height - anchor.top + _gap,
            width: _menuWidth,
            child: FadeTransition(
              opacity: curved,
              child: ScaleTransition(
                alignment: alignment,
                scale: Tween<double>(
                  begin: AppMenu.scaleFrom,
                  end: 1,
                ).animate(curved),
                child: _MenuCard<T>(items: items),
              ),
            ),
          ),
        ],
      );
    },
    transitionBuilder: (context, animation, _, child) => child,
  );
}

class _MenuCard<T> extends StatelessWidget {
  const _MenuCard({required this.items});

  final List<AppMenuItem<T>> items;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: AppGlass(
      drawn: true,
      radius: AppMenu.radius,
      tint: AppMenu.fill,
      shadow: const <BoxShadow>[
        BoxShadow(
          color: AppChoicePopup.shadow,
          blurRadius: AppChoicePopup.shadowBlur,
          offset: Offset(0, 8),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final (index, item) in items.indexed) ...<Widget>[
            if (index > 0)
              const Divider(height: 1, thickness: 1, color: AppMenu.divider),
            Semantics(
              button: true,
              child: InkWell(
                key: item.itemKey ?? ValueKey<String>('choice-${item.label}'),
                onTap: () => Navigator.of(context).pop(item.value),
                child: SizedBox(
                  height: _rowHeight,
                  width: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.socialName.copyWith(
                          color: item.destructive
                              ? AppColors.socialDanger
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
