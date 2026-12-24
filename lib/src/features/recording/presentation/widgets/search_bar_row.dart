import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_icon_button.dart';

/// The top of a page that is a search: the way back beside the search bar.
/// Without [onBack] the page has a header of its own and the bar stands
/// alone.
class SearchBarRow extends StatelessWidget {
  const SearchBarRow({required this.field, this.onBack, super.key});

  final Widget field;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      if (onBack case final onBack?) ...<Widget>[
        AppIconButton(
          glass: true,
          icon: AppIconAsset.previous,
          onPressed: onBack,
          tooltip: '이전 화면으로 이동',
          size: AppIconButtonSize.compact,
          tone: AppIconButtonTone.ink,
        ),
        const SizedBox(width: AppSpacing.s10),
      ],
      Expanded(child: field),
    ],
  );
}
