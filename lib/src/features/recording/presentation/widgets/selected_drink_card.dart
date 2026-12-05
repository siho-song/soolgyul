import 'package:flutter/material.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_surface.dart';
import '../../../../widgets/vintage_field.dart';
import '../../../catalog/data/catalog_drink.dart';
import '../../../catalog/data/catalog_place_names.dart';
import 'drink_result_photo.dart';

/// Over the candidates a label photo found besides the one on the card.
const String otherCandidatesTitle = '비슷한 다른 술';

/// The chosen product, shown once the result list closes so the visitor can
/// check it is the bottle they drank before answering about it; also the
/// likeliest bottle a label photo found. It lies on the page with no box.
class SelectedDrinkCard extends StatelessWidget {
  const SelectedDrinkCard({
    required this.drink,
    this.verdict,
    this.onTap,
    this.vintage,
    this.nonVintage,
    super.key,
  });

  final CatalogDrink drink;

  /// A line under the name, such as the taste-fit verdict.
  final Widget? verdict;

  /// Makes the whole card a button, with the result rows' chevron at its
  /// right to say so.
  final VoidCallback? onTap;

  /// The year typed for a wine; null for a drink that has no vintage,
  /// which shows no field.
  final TextEditingController? vintage;

  /// Whether the wine is taken as NV, the default; choosing 빈티지 opens
  /// [vintage] for the year. Set together with [vintage].
  final ValueNotifier<bool>? nonVintage;

  @override
  Widget build(BuildContext context) {
    final facts = <String>[
      ?drink.styleLabel,
      ?CatalogPlaceNames.place(
        countryCode: drink.countryCode,
        regionPath: drink.region,
      ),
      ?drink.abvLabel,
    ].join(' · ');
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          const Text('찾으시는 술이 맞나요?', style: AppTextStyles.cardTitle),
          const SizedBox(height: AppSpacing.xl),
          DrinkResultPhoto(url: drink.photoUrl, selected: false, size: 148),
          const SizedBox(height: AppSpacing.lg),
          Text(
            drink.displayName,
            textAlign: TextAlign.center,
            style: AppTextStyles.cardTitle,
          ),
          if (verdict case final verdict?) ...<Widget>[
            const SizedBox(height: AppSpacing.s6),
            verdict,
          ],
          if (drink.nameEn case final nameEn?) ...<Widget>[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              nameEn,
              textAlign: TextAlign.center,
              style: AppTextStyles.body,
            ),
          ],
          if (facts.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              facts,
              textAlign: TextAlign.center,
              style: AppTextStyles.caption,
            ),
          ],
          if (vintage case final vintage?) ...<Widget>[
            const SizedBox(height: AppSpacing.lg),
            VintageField(
              controller: vintage,
              nonVintage: nonVintage!,
              keyPrefix: 'selected-drink',
            ),
          ],
        ],
      ),
    );
    return AppSection(
      child: onTap == null
          ? content
          : Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                child: Stack(
                  fit: StackFit.passthrough,
                  children: <Widget>[
                    content,
                    const Positioned(
                      top: 0,
                      bottom: 0,
                      right: 0,
                      child: Center(
                        child: AppIcon(
                          AppIconAsset.next,
                          size: AppSizes.iconMd,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
