import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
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
/// carries a small + 친구 at the right.
///
/// [magazine] builds the articles' page around the header it is handed;
/// [friends] is the body of the other.
class FeedScreen extends StatefulWidget {
  const FeedScreen({
    required this.magazine,
    required this.friends,
    required this.onAddFriend,
    required this.onRefresh,
    super.key,
  });

  final Widget Function(Widget header) magazine;
  final Widget friends;
  final VoidCallback onAddFriend;

  /// 친구 was pulled down.
  final VoidCallback onRefresh;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  FeedPart _part = FeedPart.friends;

  Widget get _header => FeedHeader(
    part: _part,
    onChanged: (part) => setState(() => _part = part),
    onAddFriend: widget.onAddFriend,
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
              horizontalPadding: AppSpacing.socialX,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _header,
                  const SizedBox(height: AppSpacing.md),
                  widget.friends,
                ],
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
    super.key,
  });

  final FeedPart part;
  final ValueChanged<FeedPart> onChanged;
  final VoidCallback onAddFriend;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.lg),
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
        if (part == FeedPart.friends)
          _AddFriendButton(
            key: const ValueKey<String>('feed-add-friend'),
            onPressed: onAddFriend,
          ),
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

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    header: selected,
    child: InkWell(
      onTap: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minimumTapTarget),
        child: Align(
          widthFactor: 1,
          alignment: Alignment.centerLeft,
          child: Text(
            label,
            style: AppTextStyles.socialTitle.copyWith(
              color: selected ? AppColors.textPrimary : AppColors.textHint,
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
  Widget build(BuildContext context) => Material(
    color: AppColors.socialSand,
    borderRadius: BorderRadius.circular(AppRadii.chip),
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadii.chip),
      onTap: onPressed,
      child: const Padding(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.s6,
        ),
        child: Text('+ 친구', style: AppTextStyles.socialChip),
      ),
    ),
  );
}
