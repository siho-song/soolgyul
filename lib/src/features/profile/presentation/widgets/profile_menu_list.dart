import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_card.dart';
import '../../../../widgets/app_press_scale.dart';

/// One card of rows on the 내 정보 tab, each its picture, its name and an
/// arrow.
class ProfileMenuList extends StatelessWidget {
  const ProfileMenuList({super.key, required this.items});

  final List<ProfileMenuItem> items;

  @override
  Widget build(BuildContext context) => AppCard(
    children: <Widget>[
      for (final item in items)
        AppCardRow(
          key: item.key,
          title: item.title,
          leading: _MenuPicture(item.icon, size: 28),
          onPressed: item.onPressed,
        ),
    ],
  );
}

/// What the member saved, side by side right under their profile: a large
/// picture on its own pastel tile and the name under it.
class ProfileDrawer extends StatelessWidget {
  const ProfileDrawer({super.key, required this.items});

  final List<ProfileMenuItem> items;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final (index, item) in items.indexed) ...<Widget>[
          if (index > 0) const SizedBox(width: AppSpacing.s10),
          Expanded(child: _DrawerTile(item)),
        ],
      ],
    ),
  );
}

class _DrawerTile extends StatelessWidget {
  const _DrawerTile(this.item);

  final ProfileMenuItem item;

  static const _radius = BorderRadius.all(Radius.circular(AppRadii.noteCard));

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: AppPressScale(
      builder: (context, onPressedChanged) => DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.surfaceCard,
          borderRadius: _radius,
          boxShadow: AppShadows.card,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: item.key,
            borderRadius: _radius,
            onTap: item.onPressed,
            onHighlightChanged: onPressedChanged,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xs,
                AppSpacing.s14,
                AppSpacing.xs,
                AppSpacing.md,
              ),
              child: Column(
                children: <Widget>[
                  _MenuPicture(item.icon, size: 48),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    item.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.profileTileName,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _MenuPicture extends StatelessWidget {
  const _MenuPicture(this.icon, {required this.size});

  final ProfileMenuIcon icon;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    icon.asset,
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
  );
}

class ProfileMenuItem {
  const ProfileMenuItem({
    required this.title,
    required this.onPressed,
    required this.icon,
    this.key,
  });

  final Key? key;

  final ProfileMenuIcon icon;
  final String title;
  final VoidCallback onPressed;
}

/// The picture a row of 내 정보 leads with, one icon each: the three
/// of [ProfileDrawer] sit on their own pastel tile, the rest are drawn in espresso line
/// with a warm tint.
enum ProfileMenuIcon {
  interests,
  savedDrinks('saved_drinks'),
  favoriteDrinks('favorite_drinks'),
  glossary,
  friends,
  myFeed('my_feed'),
  policy,
  notice,
  inquiry;

  const ProfileMenuIcon([this._file]);

  final String? _file;

  String get asset => 'assets/icons/profile/${_file ?? name}.webp';
}
