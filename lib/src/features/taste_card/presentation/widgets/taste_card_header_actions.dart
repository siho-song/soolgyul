import 'package:flutter/material.dart';

import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_top_bar.dart';

/// 친구 공개, 수정 and 삭제 at the right end of a saved card's header in the
/// app, each an icon of its own where it applies; a header with none draws
/// none.
class TasteCardHeaderActions extends StatelessWidget {
  const TasteCardHeaderActions({
    this.onEdit,
    this.onDelete,
    this.onSharing,
    super.key,
  }) : assert(onEdit != null || onDelete != null, 'no action to show');

  /// Whether this record is shown to friends; null leaves it out.
  final VoidCallback? onSharing;

  /// 수정: turns the card to its 테이스팅 노트; null leaves it out.
  final VoidCallback? onEdit;

  /// 삭제, which asks first; null leaves it out.
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      if (onSharing case final onSharing?)
        AppTopBarIconAction(
          key: const ValueKey<String>('taste-card-sharing'),
          icon: AppIconAsset.friends,
          onPressed: onSharing,
          tooltip: '친구 공개',
        ),
      if (onEdit case final onEdit?)
        AppTopBarIconAction(
          key: const ValueKey<String>('taste-card-edit'),
          icon: AppIconAsset.edit,
          onPressed: onEdit,
          tooltip: '수정',
        ),
      if (onDelete case final onDelete?)
        AppTopBarIconAction(
          key: const ValueKey<String>('taste-card-delete'),
          icon: AppIconAsset.trash,
          onPressed: onDelete,
          tooltip: '삭제',
        ),
    ],
  );
}
