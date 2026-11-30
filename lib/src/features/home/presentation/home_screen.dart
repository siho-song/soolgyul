import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/async_shown.dart';
import '../../../widgets/kept_text.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_brand_logo.dart';
import '../../../widgets/app_chip.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_page_scroll_view.dart';
import '../../../widgets/app_surface.dart';
import '../data/home_providers.dart';
import 'first_record_invite.dart';
import 'soolgyul_letters_card.dart';
import 'taste_fit_search_entry.dart';

/// The home tab: the fit search and the member's taste letters. A member
/// who has no record yet is shown the first-record invite in their place.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    required this.onOpenSoolgyulLetters,
    required this.onOpenTasteFit,
    required this.onStartRecord,
    this.onScanLabel,
    this.onFindOnMenu,
    this.onFindInPhoto,
    this.fitJudgments,
    this.onRefresh,
    super.key,
  });

  final VoidCallback onOpenSoolgyulLetters;
  final VoidCallback onOpenTasteFit;

  /// Starts a record: 기록하기 at the top right, and the invite's button.
  final VoidCallback onStartRecord;

  /// Opens the taste-fit search straight into a label photo; `null` hides
  /// the camera button (the web reads no labels).
  final VoidCallback? onScanLabel;

  /// Under the search field: the drinks a menu shot at a bar names, and
  /// those a screenshot already on the phone names (a shopping app's
  /// cart). `null` hides the button.
  final VoidCallback? onFindOnMenu;
  final VoidCallback? onFindInPhoto;

  /// 최근 스캔한 술, under the fit search; it draws nothing while it has no
  /// judgment. `null` leaves it out.
  final Widget? fitJudgments;

  static const String findOnMenuLabel = '메뉴판으로 찾기';
  static const String findOnMenuNote = '술집 메뉴판을 찍어서';
  static const String findInPhotoLabel = '앨범 사진으로 찾기';
  static const String findInPhotoNote = '장바구니·캡처 사진에서';

  /// Pulling home down asks for the letters again, for a card saved on
  /// the web or another device.
  final Future<void> Function()? onRefresh;

  /// Whether the member is known to have no record. Not while the letters
  /// load or after they failed to, where the home stays as it is.
  bool _hasNoRecord(WidgetRef ref) {
    if (ref.watch(tasteLettersGatewayProvider) == null) return false;
    final loaded = shownValue(ref.watch(tasteLettersProvider));
    return loaded != null && (loaded.state?.recordCount ?? 0) == 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MainTabScrollView(
      topPadding: 0,
      onRefresh: onRefresh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // The room above the logo is the same as under it, so the chip
          // centred on this box is level with the logo and has its whole
          // tap target inside the page.
          Stack(
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.only(top: AppSpacing.lg),
                child: _HomeLogo(),
              ),
              Positioned.fill(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: AppChip(
                    key: const ValueKey<String>('home-record-chip'),
                    label: '기록하기',
                    leadingIcon: AppIconAsset.edit,
                    onPressed: onStartRecord,
                  ),
                ),
              ),
            ],
          ),
          // A little more room under the header than above it.
          const SizedBox(height: AppSpacing.sm),
          if (_hasNoRecord(ref))
            FirstRecordInvite(onStart: onStartRecord)
          else
            ..._parts(),
        ],
      ),
    );
  }

  /// The home's parts, on the page with a line between each: the fit
  /// search, the judgments made lately (when there are any) and the letters.
  List<Widget> _parts() => <Widget>[
    AppSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text('고민 중인 술이 있나요?', style: AppTextStyles.sectionTitle),
          const SizedBox(height: AppSpacing.sm),
          const KeptText(
            '라벨을 촬영하거나 검색해\n내 입맛과의 궁합을 확인해 보세요.',
            style: AppTextStyles.detail,
          ),
          const SizedBox(height: AppSpacing.s14),
          TasteFitSearchEntry(onOpen: onOpenTasteFit, onScanLabel: onScanLabel),
          if (onFindOnMenu != null || onFindInPhoto != null) ...<Widget>[
            const SizedBox(height: AppSpacing.s10),
            // Two tiles side by side, each as tall as the taller.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (onFindOnMenu case final open?)
                    Expanded(
                      child: _FindTile(
                        key: const ValueKey<String>('home-find-on-menu'),
                        icon: AppIconAsset.camera,
                        label: findOnMenuLabel,
                        note: findOnMenuNote,
                        onPressed: open,
                      ),
                    ),
                  if (onFindOnMenu != null && onFindInPhoto != null)
                    const SizedBox(width: AppSpacing.sm),
                  if (onFindInPhoto case final open?)
                    Expanded(
                      child: _FindTile(
                        key: const ValueKey<String>('home-find-in-photo'),
                        icon: AppIconAsset.photoUpload,
                        label: findInPhotoLabel,
                        note: findInPhotoNote,
                        onPressed: open,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
    ?fitJudgments,
    const AppSectionRule(),
    SoolgyulLettersCard(onOpen: onOpenSoolgyulLetters),
  ];
}

/// The 술결 logo at the top left of the home, where the other main tabs
/// write their name, with the same room under it.
class _HomeLogo extends StatelessWidget {
  const _HomeLogo();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.lg),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        header: true,
        child: const AppBrandLogo(key: ValueKey<String>('home-logo')),
      ),
    ),
  );
}

/// A way to find drinks by photo, as a tile: its icon on top, then its name
/// and what it is for.
class _FindTile extends StatelessWidget {
  const _FindTile({
    required this.icon,
    required this.label,
    required this.note,
    required this.onPressed,
    super.key,
  });

  final AppIconAsset icon;
  final String label;
  final String note;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.control);
    return Semantics(
      button: true,
      label: '$label, $note',
      excludeSemantics: true,
      child: Material(
        color: AppColors.surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: AppColors.actionPrimary),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                AppIcon(
                  icon,
                  size: AppSizes.iconLg,
                  color: AppColors.actionPrimary,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  label,
                  style: AppTextStyles.menuItemTitle.copyWith(
                    color: AppColors.actionPrimaryStrong,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(note, style: AppTextStyles.caption),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
