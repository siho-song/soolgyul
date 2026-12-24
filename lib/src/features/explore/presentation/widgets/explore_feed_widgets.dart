import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/social_tokens.dart';
import '../../../../widgets/app_filter_chip.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_tap_slop.dart';
import '../../../editorial/data/editorial_article.dart';
import '../../../editorial/presentation/widgets/editorial_media_image.dart';
import '../../data/explore_tag.dart';

/// 전체 and one chip for each 주종, as over 나의 용어 사전; the chosen 주종,
/// if any, filters the feed. The row runs edge to edge under the gutter.
class ExploreTagRow extends StatelessWidget {
  const ExploreTagRow({
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final ExploreTag? selected;

  /// `null` is 전체.
  final ValueChanged<ExploreTag?> onSelected;

  @override
  Widget build(BuildContext context) => AppTapSlop(
    slop: AppFilterChip.rowTapSlop,
    along: Axis.horizontal,
    child: SingleChildScrollView(
      key: const ValueKey<String>('explore-tag-row'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: SocialLayout.pageX),
      child: Row(
        children: <Widget>[
          for (final (tag, label) in <(ExploreTag?, String)>[
            (null, '전체'),
            for (final tag in ExploreTag.values) (tag, tag.label),
          ]) ...<Widget>[
            AppFilterChip(
              key: ValueKey<String>('explore-tag-${tag?.name ?? 'all'}'),
              label: label,
              selected: tag == selected,
              filled: true,
              onPressed: () => onSelected(tag),
            ),
            const SizedBox(width: AppSpacing.s6),
          ],
        ],
      ),
    ),
  );
}

class ExploreArticleCard extends StatelessWidget {
  const ExploreArticleCard({
    required this.article,
    required this.onPressed,
    super.key,
  });

  final EditorialArticle article;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: articleSpokenName(article),
    hint: '이야기 열기',
    excludeSemantics: true,
    onTap: onPressed,
    child: ClipRRect(
      key: ValueKey<String>('explore-article-${article.id}'),
      borderRadius: BorderRadius.circular(AppRadii.compactCard),
      child: AspectRatio(
        aspectRatio: editorialPhotoAspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            EditorialMediaImage(media: article.coverMedia),
            if (article.gallery.length > 1)
              const Positioned(
                top: AppSpacing.s10,
                right: AppSpacing.s10,
                child: _GalleryMark(),
              ),
            Material(
              color: Colors.transparent,
              child: InkWell(onTap: onPressed),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Covers two to a row, in the order given.
class ExploreArticleGrid extends StatelessWidget {
  const ExploreArticleGrid({
    required this.articles,
    required this.onOpen,
    super.key,
  });

  static const _gap = AppSpacing.md;

  final List<EditorialArticle> articles;
  final ValueChanged<EditorialArticle> onOpen;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey<String>('explore-article-grid'),
    children: <Widget>[
      for (var index = 0; index < articles.length; index += 2) ...<Widget>[
        if (index > 0) const SizedBox(height: _gap),
        Row(
          children: <Widget>[
            Expanded(
              child: ExploreArticleCard(
                article: articles[index],
                onPressed: () => onOpen(articles[index]),
              ),
            ),
            const SizedBox(width: _gap),
            Expanded(
              child: index + 1 < articles.length
                  ? ExploreArticleCard(
                      article: articles[index + 1],
                      onPressed: () => onOpen(articles[index + 1]),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ],
    ],
  );
}

/// The mark on a cover that has more pictures behind it: white, over its
/// own soft shadow so it reads on a light picture too.
class _GalleryMark extends StatelessWidget {
  const _GalleryMark();

  @override
  Widget build(BuildContext context) => Stack(
    children: <Widget>[
      ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 2, sigmaY: 2),
        child: const AppIcon(
          AppIconAsset.stack,
          size: SocialLayout.galleryMark,
          color: AppColors.textPrimary,
        ),
      ),
      const AppIcon(
        AppIconAsset.stack,
        size: SocialLayout.galleryMark,
        color: AppColors.textOnPrimary,
      ),
    ],
  );
}
