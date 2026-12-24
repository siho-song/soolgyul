import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../design/social_tokens.dart';
import '../../../../widgets/app_icon.dart';
import '../../../friends/data/friends_words.dart';
import '../../../../widgets/app_page_scroll_view.dart';

/// The feed tab's parts.
enum FeedPart {
  friends('친구'),
  magazine('매거진');

  const FeedPart(this.label);
  final String label;
}

/// The feed tab in two parts: 친구 (their notes) and 매거진 (the articles).
/// It opens on 친구. The two names stand where the tab's title would, side
/// by side, the chosen one in ink and the other in light grey; 친구 also
/// carries 친구 추가 and the bell at the right.
///
/// [magazine] builds the articles' page around the header it is handed;
/// [friends] is the body of the other.
class FeedScreen extends StatefulWidget {
  const FeedScreen({
    required this.magazine,
    required this.friends,
    required this.onAddFriend,
    required this.onRefresh,
    this.unread = 0,
    this.onOpenNotices,
    this.onShown,
    super.key,
  });

  final Widget Function(Widget header) magazine;
  final Widget friends;
  final VoidCallback onAddFriend;

  /// 친구 was pulled down.
  final VoidCallback onRefresh;

  /// How many notices are unread: the bell's dot shows for more than none.
  final int unread;

  /// Opens 알림; without it the header has no bell.
  final VoidCallback? onOpenNotices;

  /// Told when the tab shows, to read the unread count again.
  final VoidCallback? onShown;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  FeedPart _part = FeedPart.friends;

  @override
  void initState() {
    super.initState();
    final shown = widget.onShown;
    if (shown != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => shown());
    }
  }

  Widget get _header => FeedHeader(
    part: _part,
    onChanged: (part) => setState(() => _part = part),
    onAddFriend: widget.onAddFriend,
    unread: widget.unread,
    onOpenNotices: widget.onOpenNotices,
  );

  @override
  Widget build(BuildContext context) =>
      // Each part keeps what it loaded while the other is shown.
      IndexedStack(
        index: _part.index,
        children: <Widget>[
          AppPageScrollView(
            topPadding: AppSpacing.lg,
            onRefresh: () async => widget.onRefresh(),
            child: AppContentPadding(
              horizontalPadding: SocialLayout.pageX,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[_header, widget.friends],
              ),
            ),
          ),
          widget.magazine(_header),
        ],
      );
}

/// 친구 and 매거진 as the tab's title.
class FeedHeader extends StatelessWidget {
  const FeedHeader({
    required this.part,
    required this.onChanged,
    required this.onAddFriend,
    this.unread = 0,
    this.onOpenNotices,
    super.key,
  });

  final FeedPart part;
  final ValueChanged<FeedPart> onChanged;
  final VoidCallback onAddFriend;
  final int unread;
  final VoidCallback? onOpenNotices;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      bottom: part == FeedPart.friends ? AppSpacing.s6 : AppSpacing.s14,
    ),
    child: Row(
      children: <Widget>[
        for (final each in FeedPart.values) ...<Widget>[
          _FeedTab(
            key: ValueKey<String>('feed-tab-${each.name}'),
            label: each.label,
            selected: each == part,
            onPressed: () => onChanged(each),
          ),
          const SizedBox(width: AppSpacing.lg),
        ],
        const Spacer(),
        if (part == FeedPart.friends) ...<Widget>[
          _AddFriendButton(
            key: const ValueKey<String>('feed-add-friend'),
            onPressed: onAddFriend,
          ),
          // The bell stands at the right of 친구 추가.
          if (onOpenNotices case final open?) ...<Widget>[
            const SizedBox(width: AppSpacing.sm),
            _NoticeBell(
              key: const ValueKey<String>('feed-notices'),
              unread: unread,
              onPressed: open,
            ),
          ],
        ],
      ],
    ),
  );
}

class _FeedTab extends StatelessWidget {
  const _FeedTab({
    required this.label,
    required this.selected,
    required this.onPressed,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  /// The header's height.
  static const _height = 52.0;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    header: selected,
    child: InkWell(
      onTap: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _height),
        child: Align(
          widthFactor: 1,
          alignment: Alignment.centerLeft,
          child: Text(
            label,
            style: AppTextStyles.feedTab.copyWith(
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected
                  ? AppColors.textPrimary
                  : AppColors.textWarmTertiary,
            ),
          ),
        ),
      ),
    ),
  );
}

class _AddFriendButton extends StatelessWidget {
  const _AddFriendButton({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: FriendsWords.addFriend,
    excludeSemantics: true,
    child: Material(
      color: AppColors.socialBrownSoft,
      borderRadius: BorderRadius.circular(AppRadii.chip),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.chip),
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 34),
          child: Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.s10,
              right: AppSpacing.md,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const AppIcon(
                  AppIconAsset.plus,
                  size: 15,
                  color: AppColors.actionPrimary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  FeedPart.friends.label,
                  style: AppTextStyles.feedAddFriend,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// The bell that opens 알림, with a small dot while something is unread.
class _NoticeBell extends StatelessWidget {
  const _NoticeBell({required this.unread, required this.onPressed, super.key});

  final int unread;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: FriendsWords.noticesAction,
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onPressed,
      child: SizedBox.square(
        dimension: AppSizes.minimumTapTarget,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            const AppIcon(
              AppIconAsset.bell,
              key: ValueKey<String>('feed-notices-bell'),
              size: AppSizes.iconLg,
              color: AppColors.textPrimary,
            ),
            if (unread > 0)
              const Positioned(
                top: 10,
                right: 10,
                child: DecoratedBox(
                  key: ValueKey<String>('feed-notices-dot'),
                  decoration: BoxDecoration(
                    color: AppColors.actionSave,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(dimension: 8),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
