import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/async_shown.dart';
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
import 'scan_showcase.dart';

/// The home tab: the fit search and the member's taste letters. A member
/// who has no record yet is shown the first-record invite in their place.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    required this.onOpenSoolgyulLetters,
    required this.onOpenTasteFit,
    required this.onStartRecord,
    this.onScanCamera,
    this.onFindInPhoto,
    this.fitJudgments,
    this.onRefresh,
    super.key,
  });

  final VoidCallback onOpenSoolgyulLetters;
  final VoidCallback onOpenTasteFit;

  /// Starts a record: 기록하기 at the top right, and the invite's button.
  final VoidCallback onStartRecord;

  /// Under the search field: the camera, which reads a bottle's label or
  /// a menu as the member picks, and the album, for a screenshot already
  /// on the phone (a shopping app's cart). `null` hides the tile.
  final VoidCallback? onScanCamera;
  final VoidCallback? onFindInPhoto;

  /// 최근 스캔한 술, under the fit search; it draws nothing while it has no
  /// judgment. `null` leaves it out.
  final Widget? fitJudgments;

  static const String searchChipLabel = '술 검색';
  static const String scanCameraLabel = '카메라로 찍기';
  static const String scanCameraNote = '술·메뉴판 스캔';
  static const String findInPhotoLabel = '앨범에서 찾기';
  static const String findInPhotoNote = '장바구니·SNS 캡처도 OK';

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
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    AppChip(
                      key: const ValueKey<String>('home-search-chip'),
                      label: searchChipLabel,
                      leadingIcon: AppIconAsset.search,
                      onPressed: onOpenTasteFit,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    AppChip(
                      key: const ValueKey<String>('home-record-chip'),
                      label: '기록하기',
                      leadingIcon: AppIconAsset.edit,
                      onPressed: onStartRecord,
                    ),
                  ],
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
          const ScanShowcase(),
          if (onScanCamera != null || onFindInPhoto != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            // Two white cards side by side, each as tall as the taller.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (onScanCamera case final open?)
                    Expanded(
                      child: _FindTile(
                        key: const ValueKey<String>('home-scan-camera'),
                        picture: 'assets/images/home/scan_camera.webp',
                        label: scanCameraLabel,
                        note: scanCameraNote,
                        onPressed: open,
                      ),
                    ),
                  if (onScanCamera != null && onFindInPhoto != null)
                    const SizedBox(width: AppSpacing.sm),
                  if (onFindInPhoto case final open?)
                    Expanded(
                      child: _FindTile(
                        key: const ValueKey<String>('home-find-in-photo'),
                        picture: 'assets/images/home/scan_album.webp',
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

/// A way to find drinks by photo, as a white card: its picture, then its
/// name and what it is for, in the middle, with a chevron at the top right.
class _FindTile extends StatelessWidget {
  const _FindTile({
    required this.picture,
    required this.label,
    required this.note,
    required this.onPressed,
    super.key,
  });

  /// The picture's side.
  static const double size = 64;

  final String picture;
  final String label;
  final String note;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.card);
    return Semantics(
      button: true,
      label: '$label, $note',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: AppShadows.homeScanTile,
        ),
        child: Material(
          color: AppColors.surfaceCard,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onPressed,
            child: Stack(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Center(
                        child: Image.asset(picture, width: size, height: size),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.menuItemTitle.copyWith(
                          color: AppColors.actionPrimaryStrong,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      // One line; a narrow card shrinks it a little.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(note, style: AppTextStyles.caption),
                      ),
                    ],
                  ),
                ),
                const Positioned(
                  top: AppSpacing.sm,
                  right: AppSpacing.sm,
                  child: AppIcon(
                    AppIconAsset.next,
                    size: AppSizes.iconMd,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
