import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/async_shown.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_brand_logo.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_chip.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_glass.dart';
import '../../../widgets/app_colour_icon.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_icon_button.dart';
import '../../../widgets/app_menu.dart' show anchorRectOf;
import '../../../widgets/app_page_scroll_view.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_surface.dart';
import '../../home_tour/presentation/widgets/home_tour.dart';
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

  /// The camera icon at the search bar's right end opens a sheet with these
  /// two ways to find a drink by photo: the label camera and the album.
  /// `null` leaves that way out of the sheet; with both null the camera is
  /// not drawn.
  final VoidCallback? onScanCamera;
  final VoidCallback? onFindInPhoto;

  /// 최근 스캔한 술, under the fit search; with no scan yet it is not
  /// there. `null` leaves it out.
  final Widget? fitJudgments;

  /// The 인기 라인업 cards: under the fit search and above 최근 스캔한 술.
  /// `null` leaves it out.
  final Widget? lineups;

  static const String heroHeadline = '오늘은 어떤 술을\n찾아볼까요?';
  static const String findCopy = '이 술, 나한테 맞을까?';
  static const String scanCameraLabel = '카메라로 찍기';
  static const String scanCameraNote = '술병 · 메뉴판';
  static const String findInPhotoLabel = '앨범에서 찾기';
  static const String findInPhotoNote = '장바구니 · 캡처';
  static const String tasteCardEyebrow = '결이의 관찰 일지';
  static const String tasteCardTitle = '어느새 파악당한 내 술 취향';

  /// What the 결이 banner answers until the page behind it is made.
  static const String comingSoonTitle = '아직 준비 중인 기능이에요';
  static const String comingSoonBody = '제가 취향을 열심히 살펴보고 있어요.\n조금만 기다려 주세요!';

  static Future<void> _tellComingSoon(BuildContext context) =>
      showAppDialog<void>(
        context: context,
        builder: (dialogContext) => AppDialogBody(
          title: comingSoonTitle,
          body: comingSoonBody,
          actions: <Widget>[
            AppButton(
              key: const ValueKey<String>('home-coming-soon-confirm'),
              label: '확인',
              size: AppButtonSize.popup,
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
        ),
      );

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
                    TourSpot(
                      step: HomeTourStep.record,
                      child: AppChip(
                        key: const ValueKey<String>('home-record-chip'),
                        label: '기록하기',
                        variant: AppChipVariant.filled,
                        tone: AppChipTone.brand,
                        leading: startingRecord
                            ? const SizedBox.square(
                                dimension: AppSizes.iconXs,
                                child: AppSmallSpinner(
                                  semanticsLabel: '기록을 준비하는 중',
                                ),
                              )
                            : const AppColourIcon(
                                AppColourIconAsset.pencil,
                                size: 18,
                              ),
                        onPressed: startingRecord ? null : onStartRecord,
                      ),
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
            ..._parts(context),
        ],
      ),
    );
  }

  /// The home's parts: the fit search with its photo menu and the 결이
  /// card banner, then the lineups to check without a photo and the scans
  /// made lately.
  List<Widget> _parts(BuildContext context) => <Widget>[
    AppSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Room under the header, and for the stack's top edge.
          const SizedBox(height: AppSpacing.xl),
          const Text(heroHeadline, style: AppTextStyles.screenTitle),
          const SizedBox(height: AppSpacing.lg),
          TourSpot(
            step: HomeTourStep.search,
            onTap: onOpenTasteFit,
            child: _HomeSearchBar(
              key: const ValueKey<String>('home-search-bar'),
              label: findCopy,
              onPressed: onOpenTasteFit,
              onOpenCamera: onScanCamera != null || onFindInPhoto != null
                  ? (anchor) => _showFindMenu(context, anchor)
                  : null,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _GyeolTasteBanner(
            key: const ValueKey<String>('home-gyeol-banner'),
            onPressed: () => unawaited(_tellComingSoon(context)),
          ),
        ],
      ),
    ),
    ?lineups,
    ?fitJudgments,
  ];

  /// The camera icon's menu: a compact glass card that drops under the
  /// button, with the photo ways in, each only when the home has it.
  Future<void> _showFindMenu(BuildContext context, Rect anchor) =>
      showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: '닫기',
        barrierColor: AppFindMenu.barrier,
        transitionDuration: AppFindMenu.duration,
        pageBuilder: (context, animation, _) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          final screen = MediaQuery.sizeOf(context);
          final right = (screen.width - anchor.right).clamp(
            AppFindMenu.screenEdge,
            screen.width,
          );
          return Stack(
            children: <Widget>[
              Positioned(
                top: anchor.bottom + AppFindMenu.gap,
                right: right,
                width: AppFindMenu.width,
                child: FadeTransition(
                  opacity: curved,
                  child: ScaleTransition(
                    alignment: Alignment.topRight,
                    scale: Tween<double>(
                      begin: AppFindMenu.scaleFrom,
                      end: 1,
                    ).animate(curved),
                    child: _FindMenu(
                      onScanCamera: onScanCamera,
                      onFindInPhoto: onFindInPhoto,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
        transitionBuilder: (_, _, _, child) => child,
      );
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

/// The home's fit search: a warm sand pill that opens the taste-fit search,
/// with a warm brown camera circle at its right end that offers the two
/// photo ways in.
class _HomeSearchBar extends StatelessWidget {
  const _HomeSearchBar({
    required this.label,
    required this.onPressed,
    this.onOpenCamera,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;

  /// Opens the photo menu under this button; `null` leaves the camera out
  /// (the web has no reader).
  final ValueChanged<Rect>? onOpenCamera;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.pill);
    return Material(
      color: AppColors.warmSandSoft,
      shape: RoundedRectangleBorder(borderRadius: radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.xl,
              right: AppSpacing.s6,
            ),
            child: Row(
              children: <Widget>[
                const AppIcon(
                  AppIconAsset.search,
                  size: AppSizes.iconMd,
                  color: AppColors.textTertiary,
                ),
                const SizedBox(width: AppSpacing.s10),
                Expanded(
                  child: Text(
                    label,
                    key: const ValueKey<String>('home-find-copy'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.itemTitle.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ),
                if (onOpenCamera case final openCamera?) ...<Widget>[
                  const SizedBox(width: AppSpacing.xs),
                  Builder(
                    builder: (buttonContext) => AppIconButton(
                      key: const ValueKey<String>('home-camera-button'),
                      icon: AppIconAsset.camera,
                      tooltip: '사진으로 찾기',
                      variant: AppIconButtonVariant.filled,
                      tone: AppIconButtonTone.onAccent,
                      size: AppIconButtonSize.compact,
                      onPressed: () => openCamera(anchorRectOf(buttonContext)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The camera icon's menu: a compact glass card that drops under the
/// button with the photo ways in, each closing the menu before it opens its
/// flow.
class _FindMenu extends StatelessWidget {
  const _FindMenu({required this.onScanCamera, required this.onFindInPhoto});

  final VoidCallback? onScanCamera;
  final VoidCallback? onFindInPhoto;

  void _choose(BuildContext context, VoidCallback? open) {
    Navigator.of(context).pop();
    open?.call();
  }

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: AppGlass(
      key: const ValueKey<String>('home-camera-sheet'),
      drawn: true,
      radius: AppFindMenu.radius,
      tint: AppFindMenu.fill,
      border: AppFindMenu.border,
      shadow: AppFindMenu.shadow,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (onScanCamera case final open?)
            _FindOption(
              key: const ValueKey<String>('home-scan-camera'),
              icon: AppIconAsset.camera,
              label: HomeScreen.scanCameraLabel,
              note: HomeScreen.scanCameraNote,
              onPressed: () => _choose(context, open),
            ),
          if (onScanCamera != null && onFindInPhoto != null)
            const Divider(height: 1, thickness: 1, color: AppFindMenu.divider),
          if (onFindInPhoto case final open?)
            _FindOption(
              key: const ValueKey<String>('home-find-in-photo'),
              icon: AppIconAsset.photoUpload,
              label: HomeScreen.findInPhotoLabel,
              note: HomeScreen.findInPhotoNote,
              onPressed: () => _choose(context, open),
            ),
        ],
      ),
    ),
  );
}

/// One way in on the photo menu: its icon in a sand box, its name and what
/// it is for.
class _FindOption extends StatelessWidget {
  const _FindOption({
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
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$label, $note',
    excludeSemantics: true,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.s10,
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: AppFindMenu.iconBox,
                height: AppFindMenu.iconBox,
                decoration: BoxDecoration(
                  color: AppColors.warmSand,
                  borderRadius: BorderRadius.circular(AppRadii.optionIcon),
                ),
                alignment: Alignment.center,
                child: AppIcon(
                  icon,
                  size: AppSizes.iconMd,
                  color: AppColors.espresso,
                ),
              ),
              const SizedBox(width: AppSpacing.s10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      style: AppTextStyles.itemTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      note,
                      style: AppTextStyles.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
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

/// The one-line banner to what 결이 has seen of the member's taste: a white hairline card with
/// 결이 holding a glass beside its words.
class _GyeolTasteBanner extends StatelessWidget {
  const _GyeolTasteBanner({required this.onPressed, super.key});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      // A crisp white card with a hairline edge, so it stands apart from the
      // warm sand search pill just above it.
      color: AppColors.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.compactCard)),
        side: BorderSide(color: AppColors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.sm,
            AppSpacing.sm,
          ),
          child: Row(
            children: <Widget>[
              Image.asset(
                'assets/mascot/gyeol_glass.webp',
                key: const ValueKey<String>('home-gyeol-mascot'),
                height: 56,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      HomeScreen.tasteCardEyebrow,
                      style: AppTextStyles.labelSmall.copyWith(
                        color: AppColors.textWarmTertiary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    const Text(
                      HomeScreen.tasteCardTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.cardTitle,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              const AppIcon(
                AppIconAsset.next,
                size: AppSizes.iconSm,
                color: AppColors.textWarmTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
