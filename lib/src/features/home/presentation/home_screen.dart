import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/async_shown.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_brand_logo.dart';
import '../../../widgets/app_chip.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_page_scroll_view.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_surface.dart';
import '../../preferences/data/preference_history_providers.dart';
import 'first_record_invite.dart';

/// The home tab: the fit search. A member who has no record yet is shown
/// the first-record invite in its place.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    required this.onOpenTasteFit,
    required this.onStartRecord,
    this.startingRecord = false,
    this.onScanCamera,
    this.onFindInPhoto,
    this.fitJudgments,
    this.lineups,
    this.onRefresh,
    super.key,
  });

  final VoidCallback onOpenTasteFit;

  /// Starts a record: 기록하기 at the top right, and the invite's button.
  final VoidCallback onStartRecord;

  /// 기록하기 was pressed and waits for the server before the record opens:
  /// the chip turns and takes no second tap.
  final bool startingRecord;

  /// Under the search field: the camera, which reads a bottle's label or
  /// a menu as the member picks, and the album, for a screenshot already
  /// on the phone (a shopping app's cart). `null` hides the tile.
  final VoidCallback? onScanCamera;
  final VoidCallback? onFindInPhoto;

  /// 최근 스캔한 술, under the fit search; with no scan yet it is not
  /// there. `null` leaves it out.
  final Widget? fitJudgments;

  /// The 인기 라인업 cards: right under the fit search for a
  /// member with no scan, under 최근 스캔한 술 otherwise. `null` leaves it
  /// out.
  final Widget? lineups;

  static const String findCopy = '술병·메뉴판 찍고 나한테 맞는 술 찾기';
  static const String searchChipLabel = '술 검색';
  static const String scanCameraLabel = '카메라로 찍기';
  static const String scanCameraNote = '술병 · 메뉴판';
  static const String findInPhotoLabel = '앨범에서 찾기';
  static const String findInPhotoNote = '장바구니 · 캡처';

  /// Pulling home down asks for the records again, for a card saved on
  /// the web or another device.
  final Future<void> Function()? onRefresh;

  /// Whether the member is known to have no record. Not while the newest
  /// record's date loads or after it failed to, where the home stays as it is.
  bool _hasNoRecord(WidgetRef ref) {
    if (ref.watch(preferenceHistoryGatewayProvider) == null) return false;
    final latest = ref.watch(historyLatestProvider);
    if (!latest.hasValue || latest.isReloading) return false;
    if (latest.error is FailedSinceSignOut) return false;
    return latest.value == null;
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
                      leading: startingRecord
                          ? const SizedBox.square(
                              dimension: AppSizes.iconXs,
                              child: AppSmallSpinner(
                                semanticsLabel: '기록을 준비하는 중',
                              ),
                            )
                          : null,
                      leadingIcon: startingRecord ? null : AppIconAsset.edit,
                      onPressed: startingRecord ? null : onStartRecord,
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

  /// The home's parts: the fit search, the scans made lately and the
  /// lineups to check without a photo.
  List<Widget> _parts() => <Widget>[
    AppSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Room under the header, and for the stack's top edge.
          const SizedBox(height: AppSpacing.xl),
          const Text(
            findCopy,
            key: ValueKey<String>('home-find-copy'),
            style: AppTextStyles.cardTitle,
          ),
          if (onScanCamera != null || onFindInPhoto != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            // Two plain cards side by side, each as tall as the taller.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (onScanCamera case final open?)
                    Expanded(
                      child: _FindTile(
                        key: const ValueKey<String>('home-scan-camera'),
                        icon: AppIconAsset.camera,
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
    ?lineups,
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

/// A way to find drinks by photo, as a plain card: a line icon at the
/// left, its name and what it is for beside it.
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
    final radius = BorderRadius.circular(AppRadii.compactCard);
    return Semantics(
      button: true,
      label: '$label, $note',
      excludeSemantics: true,
      // A touch lighter than the paper, with one thin line round it.
      child: Material(
        color: AppColors.surfaceCard.withValues(alpha: .55),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: AppColors.borderStrong),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.lg,
            ),
            child: Row(
              children: <Widget>[
                AppIcon(
                  icon,
                  size: AppSizes.iconLg,
                  color: AppColors.textPrimary,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(label, style: AppTextStyles.menuItemTitle),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(note, style: AppTextStyles.caption),
                    ],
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
