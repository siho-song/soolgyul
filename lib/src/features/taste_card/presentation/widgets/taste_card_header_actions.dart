import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_menu.dart';
import '../../../../widgets/app_colour_icon.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_top_bar.dart';
import '../../../friends/data/friends_words.dart';

enum _CardAction { sharing, edit, delete }

/// What the header asks about the drink of the card: whether it is among
/// 내 노트함 (null when that cannot be read, which leaves the bookmark out).
typedef FavoriteReader = Future<bool?> Function();

/// Puts the drink among 내 노트함 (true) or takes it out (false); whether
/// it went through.
typedef FavoriteSetter = Future<bool> Function(bool favorite);

/// The right end of a saved card's header in the app: a share button when
/// the card can be shared, a bookmark for 내 노트함 (outlined, filled once
/// kept; read when the header opens), and one ⋯. The ⋯ drops a menu under it
/// with 공개 범위, 수정 and 삭제, each where it applies.
class TasteCardHeaderActions extends StatefulWidget {
  const TasteCardHeaderActions({
    this.onEdit,
    this.onDelete,
    this.onSharing,
    this.onShare,
    this.readFavorite,
    this.onFavorite,
    super.key,
  }) : assert(onEdit != null || onDelete != null, 'no action to show');

  /// 공유: sends the record's card; null leaves the button out.
  final VoidCallback? onShare;

  /// Whether the drink is among 내 노트함, read when the header opens; with
  /// [onFavorite] it gives the header its bookmark.
  final FavoriteReader? readFavorite;

  /// Puts the drink among 내 노트함 or takes it out.
  final FavoriteSetter? onFavorite;

  /// 공개 범위: who sees this record; null leaves it out.
  final VoidCallback? onSharing;

  /// 수정: turns the card to its 테이스팅 노트; null leaves it out.
  final VoidCallback? onEdit;

  /// 삭제, which asks first; null leaves it out.
  final VoidCallback? onDelete;

  @override
  State<TasteCardHeaderActions> createState() => _TasteCardHeaderActionsState();
}

class _TasteCardHeaderActionsState extends State<TasteCardHeaderActions> {
  bool? _favorite;
  bool _asking = false;

  bool get _hasBookmark =>
      widget.readFavorite != null && widget.onFavorite != null;

  @override
  void initState() {
    super.initState();
    if (_hasBookmark) unawaited(_read());
  }

  Future<void> _read() async {
    final kept = await widget.readFavorite!();
    if (mounted) setState(() => _favorite = kept);
  }

  Future<void> _toggleFavorite() async {
    final kept = _favorite;
    if (kept == null || _asking) return;
    _asking = true;
    final done = await widget.onFavorite!(!kept);
    _asking = false;
    if (done && mounted) setState(() => _favorite = !kept);
  }

  Future<void> _open(BuildContext context) async {
    final anchor = anchorRectOf(context);
    final chosen = await showAppMenu<_CardAction>(
      context,
      anchor: anchor,
      items: <AppMenuItem<_CardAction>>[
        if (widget.onSharing != null)
          const AppMenuItem<_CardAction>(
            label: '공개 범위',
            value: _CardAction.sharing,
          ),
        if (widget.onEdit != null)
          const AppMenuItem<_CardAction>(label: '수정', value: _CardAction.edit),
        if (widget.onDelete != null)
          const AppMenuItem<_CardAction>(
            label: '삭제',
            value: _CardAction.delete,
            destructive: true,
          ),
      ],
    );
    switch (chosen) {
      case _CardAction.sharing:
        widget.onSharing?.call();
      case _CardAction.edit:
        widget.onEdit?.call();
      case _CardAction.delete:
        widget.onDelete?.call();
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final kept = _favorite;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (widget.onShare != null) ...<Widget>[
          AppTopBarIconAction(
            key: const ValueKey<String>('taste-card-share'),
            icon: AppIconAsset.share,
            onPressed: widget.onShare,
            tooltip: ShareWords.shareTooltip,
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
        if (_hasBookmark && kept != null) ...<Widget>[
          AppTopBarIconAction(
            key: ValueKey<String>(
              kept ? 'taste-card-favorite-on' : 'taste-card-favorite-off',
            ),
            mark: SaveMark(saved: kept, size: AppSizes.headerIcon),
            onPressed: () => unawaited(_toggleFavorite()),
            tooltip: kept ? ShareWords.unmakeFavorite : ShareWords.makeFavorite,
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
        Builder(
          builder: (context) => AppTopBarIconAction(
            key: const ValueKey<String>('taste-card-more'),
            icon: AppIconAsset.more,
            onPressed: () => _open(context),
            tooltip: '더 보기',
          ),
        ),
      ],
    );
  }
}
