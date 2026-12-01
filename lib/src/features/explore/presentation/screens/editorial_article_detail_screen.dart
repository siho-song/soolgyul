import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_page_indicator.dart';
import '../../../editorial/data/editorial_article.dart';
import '../../../editorial/presentation/widgets/editorial_media_image.dart';
import '../../data/explore_tag.dart';

/// A post read like a card-news story: the swipeable photos first, then the
/// plain-text body when the post has one, and its hashtags.
class EditorialArticleDetailScreen extends StatelessWidget {
  const EditorialArticleDetailScreen({required this.article, super.key});

  final EditorialArticle article;

  @override
  Widget build(BuildContext context) {
    final photos = article.gallery;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SizedBox(height: AppSpacing.sm),
          // The photos run edge to edge; everything else keeps the gutter.
          if (photos.isNotEmpty) ...<Widget>[
            _CardViewer(photos: photos),
            const SizedBox(height: AppSpacing.lg),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.screenX),
              child: Divider(height: 1, color: AppColors.borderSubtle),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenX,
              0,
              AppSpacing.screenX,
              AppSpacing.massive,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (article.body.trim().isNotEmpty) ...<Widget>[
                  SelectableText(
                    article.body,
                    style: AppTextStyles.bodyLarge.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w500,
                      height: 1.75,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                Text(
                  hashtagsFor(article).join(' '),
                  style: AppTextStyles.body.copyWith(
                    color: AppColors.actionPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The post's interests as hashtags.
List<String> hashtagsFor(EditorialArticle article) => <String>[
  for (final tag in ExploreTag.values)
    if (article.hasInterest(tag.key)) tag.hashtag,
];

/// What a screen reader says for a post photo: its place in the gallery,
/// then the editor's description of it when there is one. Card-news photos
/// carry their text inside the picture, which a screen reader cannot read.
String editorialPhotoSemanticsLabel({
  required int index,
  required int count,
  String? altText,
}) {
  final description = altText?.trim() ?? '';
  if (description.isEmpty) {
    return count > 1 ? '사진 $count장 중 ${index + 1}번째' : '사진';
  }
  return count > 1
      ? '사진 ${index + 1}/$count. $description'
      : '사진. $description';
}

/// 3:4 card-news pages swiped horizontally, edge to edge. Like Instagram, a
/// "1/6" counter sits on the photo's top-right and a dot per page below; a
/// single photo shows neither.
class _CardViewer extends StatefulWidget {
  const _CardViewer({required this.photos});

  final List<EditorialMediaAsset> photos;

  @override
  State<_CardViewer> createState() => _CardViewerState();
}

class _CardViewerState extends State<_CardViewer> {
  int _index = 0;
  bool _precached = false;

  @override
  Widget build(BuildContext context) {
    final count = widget.photos.length;
    return Column(
      children: <Widget>[
        AspectRatio(
          aspectRatio: editorialPhotoAspectRatio,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              LayoutBuilder(
                builder: (context, constraints) {
                  // A page view builds only the page on screen; the rest
                  // download now, so a swipe does not wait for one.
                  if (!_precached) {
                    _precached = true;
                    EditorialMediaImage.precache(
                      context,
                      widget.photos.skip(1),
                      constraints.maxWidth,
                    );
                  }
                  return PageView.builder(
                    key: const ValueKey<String>('editorial-article-gallery'),
                    itemCount: count,
                    onPageChanged: (index) => setState(() => _index = index),
                    // The photo says where it stands, and what it shows when
                    // the editor wrote that down; the counter and the dots
                    // over and under it are not read again.
                    itemBuilder: (context, index) => Semantics(
                      image: true,
                      label: editorialPhotoSemanticsLabel(
                        index: index,
                        count: count,
                        altText: widget.photos[index].altText,
                      ),
                      child: ExcludeSemantics(
                        child: EditorialMediaImage(media: widget.photos[index]),
                      ),
                    ),
                  );
                },
              ),
              if (count > 1)
                Positioned(
                  top: AppSpacing.md,
                  right: AppSpacing.md,
                  child: ExcludeSemantics(
                    child: DecoratedBox(
                      key: const ValueKey<String>('editorial-article-counter'),
                      decoration: BoxDecoration(
                        color: AppColors.scrim.withValues(alpha: .55),
                        borderRadius: BorderRadius.circular(AppRadii.chip),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.s10,
                          vertical: AppSpacing.xs,
                        ),
                        child: Text(
                          '${_index + 1}/$count',
                          style: AppTextStyles.labelSmall.copyWith(
                            color: AppColors.textOnPrimary,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (count > 1) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          ExcludeSemantics(
            child: AppPageIndicator(
              count: count,
              activeIndex: _index,
              dotSize: 6,
              dotSpacing: 3,
              activeColor: AppColors.actionPrimary,
              inactiveColor: AppColors.controlInactive,
            ),
          ),
        ],
      ],
    );
  }
}
