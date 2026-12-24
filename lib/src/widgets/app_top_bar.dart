import 'package:flutter/material.dart';

import '../design/app_layout.dart';
import '../design/app_tokens.dart';
import '../design/app_typography.dart';
import 'app_glass.dart';
import 'app_icon.dart';
import 'app_icon_button.dart';

enum _AppTopBarLeading { back, close, none }

/// 앱 전역의 단일 헤더 규격입니다.
///
/// 모든 화면은 고객센터 헤더와 같은 64dp 높이, 17px 제목, 48dp 버튼,
/// 24dp 아이콘을 사용합니다. 화면별 크기와 색상 재정의는 허용하지 않습니다.
class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  const AppTopBar.root({
    super.key,
    this.title,
    this.showDivider = false,
    this.actions = const <Widget>[],
    this.logoAlignment = Alignment.centerLeft,
  }) : _center = null,
       onPressed = null,
       _leading = _AppTopBarLeading.none;

  const AppTopBar.back({
    required this.onPressed,
    super.key,
    this.title,
    Widget? center,
    this.showDivider = false,
    this.actions = const <Widget>[],
  }) : assert(title == null || center == null),
       _center = center,
       logoAlignment = Alignment.center,
       _leading = _AppTopBarLeading.back;

  /// An X at the left that closes the page, and nothing at the centre.
  const AppTopBar.close({
    required this.onPressed,
    super.key,
    this.actions = const <Widget>[],
  }) : title = null,
       _center = const SizedBox.shrink(),
       showDivider = false,
       logoAlignment = Alignment.center,
       _leading = _AppTopBarLeading.close;

  const AppTopBar.logo({
    required Widget logo,
    super.key,
    this.showDivider = false,
    this.actions = const <Widget>[],
    this.logoAlignment = Alignment.centerLeft,
  }) : title = null,
       _center = logo,
       onPressed = null,
       _leading = _AppTopBarLeading.none;

  final String? title;
  final Widget? _center;
  final VoidCallback? onPressed;
  final _AppTopBarLeading _leading;
  final bool showDivider;
  final List<Widget> actions;
  final Alignment logoAlignment;

  @override
  Size get preferredSize => const Size.fromHeight(AppSizes.headerHeight);

  @override
  Widget build(BuildContext context) {
    final titleHorizontalPadding = actions.isEmpty
        ? AppSizes.headerButton
        : AppSizes.headerButton * 2;

    return SafeArea(
      bottom: false,
      child: Container(
        height: AppSizes.headerHeight,
        // No colour of its own: the page's paper runs on under the header.
        decoration: BoxDecoration(
          border: showDivider
              ? const Border(bottom: BorderSide(color: AppColors.borderSubtle))
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppLayout.headerHorizontalPadding,
            vertical: AppSpacing.sm,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              if (_leading != _AppTopBarLeading.none)
                Positioned(
                  left: 0,
                  top: 0,
                  child: AppIconButton(
                    glass: true,
                    key: _leading == _AppTopBarLeading.close
                        ? const ValueKey<String>('app-top-bar-close')
                        : null,
                    icon: _leading == _AppTopBarLeading.close
                        ? AppIconAsset.close
                        : AppIconAsset.previous,
                    onPressed: onPressed,
                    tooltip: _leading == _AppTopBarLeading.close
                        ? '닫기'
                        : '이전 화면으로 이동',
                    size: AppIconButtonSize.medium,
                    tone: AppIconButtonTone.ink,
                  ),
                ),
              if (_leading == _AppTopBarLeading.none)
                Positioned.fill(
                  child: Align(
                    alignment: logoAlignment,
                    child:
                        _center ??
                        (title == null
                            ? const SizedBox.shrink()
                            : Text(
                                title!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.appHeaderTitle,
                              )),
                  ),
                )
              else
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: titleHorizontalPadding,
                  ),
                  child:
                      _center ??
                      Text(
                        title ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.appHeaderTitle,
                      ),
                ),
              if (actions.isNotEmpty)
                Positioned(
                  right: 0,
                  top: 0,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (final action in actions)
                        _AppTopBarActionSlot(child: action),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A header action drawn with one of the app's icons, or a [mark] of its
/// own, in the header's 48 button and 24 icon.
class AppTopBarIconAction extends StatelessWidget {
  const AppTopBarIconAction({
    required this.onPressed,
    required this.tooltip,
    super.key,
    this.icon,
    this.mark,
    this.color = AppColors.textPrimary,
  }) : assert(
         (icon == null) != (mark == null),
         'give either an icon or a mark',
       );

  final AppIconAsset? icon;
  final Widget? mark;
  final VoidCallback? onPressed;
  final String tooltip;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: AppSizes.headerButton,
    child: AppGlass(
      circle: true,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          fixedSize: const Size.square(AppSizes.headerButton),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: mark ?? AppIcon(icon!, size: AppSizes.headerIcon, color: color),
      ),
    ),
  );
}

/// A short text action at the header's right end, such as `SKIP`.
class AppTopBarTextAction extends StatelessWidget {
  const AppTopBarTextAction({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: InkResponse(
      onTap: onPressed,
      radius: AppSizes.headerButton / 2,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: AppSizes.headerButton,
          minHeight: AppSizes.headerButton,
        ),
        child: Center(
          widthFactor: 1,
          child: AppGlass(
            radius: AppRadii.chip,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Text(
                label,
                maxLines: 1,
                style: AppTextStyles.sectionAction.copyWith(fontSize: 14),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// One action's place: a header button's height and at least its width,
/// wider for an action that holds more than one button.
class _AppTopBarActionSlot extends StatelessWidget {
  const _AppTopBarActionSlot({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: AppSizes.headerButton,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minWidth: AppSizes.headerButton),
      child: Center(child: child),
    ),
  );
}
