import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/async_shown.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_brand_logo.dart';
import '../../../widgets/app_chip.dart';
import '../../../widgets/app_glass.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_icon_button.dart';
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
    this.tasteNickname,
    this.onOpenTasteCard,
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

  /// The member's taste nickname on the 결이 card banner; `null` shows the
  /// banner's plain invitation.
  final String? tasteNickname;

  /// Opens the member's 술결 cards from the 결이 banner; `null` leaves the
  /// banner standing without an action.
  final VoidCallback? onOpenTasteCard;

  /// 최근 스캔한 술, under the fit search; with no scan yet it is not
  /// there. `null` leaves it out.
  final Widget? fitJudgments;

  /// The 인기 라인업 cards: under the fit search and above 최근 스캔한 술.
  /// `null` leaves it out.
  final Widget? lineups;

  static const String findCopy = '이 술, 나한테 맞을까?';
  static const String scanCameraLabel = '카메라로 찍기';
  static const String scanCameraNote = '술병 · 메뉴판';
  static const String findInPhotoLabel = '앨범에서 찾기';
  static const String findInPhotoNote = '장바구니 · 캡처';
  static const String findSheetTitle = '사진으로 찾기';
  static const String tasteCardEyebrow = '내 술결카드';
  static const String tasteCardFallback = '내 입맛 술결 카드 보기';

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
                      key: const ValueKey<String>('home-record-chip'),
                      label: '기록하기',
                      variant: AppChipVariant.filled,
                      tone: AppChipTone.espresso,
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
            ..._parts(context),
        ],
      ),
    );
  }

  /// The home's parts: the fit search with its photo sheet and the 결이
  /// card banner, then the lineups to check without a photo and the scans
  /// made lately.
  List<Widget> _parts(BuildContext context) => <Widget>[
    AppSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Room under the header, and for the stack's top edge.
          const SizedBox(height: AppSpacing.xl),
          _HomeSearchBar(
            key: const ValueKey<String>('home-search-bar'),
            label: findCopy,
            onPressed: onOpenTasteFit,
            onOpenCamera: onScanCamera != null || onFindInPhoto != null
                ? () => _showFindSheet(context)
                : null,
          ),
          const SizedBox(height: AppSpacing.md),
          _GyeolTasteBanner(
            key: const ValueKey<String>('home-gyeol-banner'),
            nickname: tasteNickname,
            onPressed: onOpenTasteCard,
          ),
        ],
      ),
    ),
    ?lineups,
    ?fitJudgments,
  ];

  /// The camera icon's sheet: a frosted glass panel over the home with the
  /// photo ways in, each only when the home has it.
  Future<void> _showFindSheet(BuildContext context) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        barrierColor: AppChoicePopup.scrim,
        elevation: 0,
        builder: (context) => _FindSheet(
          onScanCamera: onScanCamera,
          onFindInPhoto: onFindInPhoto,
        ),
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

/// The home's fit search: a large rounded field that opens the taste-fit
/// search, with a camera at its right end that offers the two photo ways
/// in.
class _HomeSearchBar extends StatelessWidget {
  const _HomeSearchBar({
    required this.label,
    required this.onPressed,
    this.onOpenCamera,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;

  /// Opens the photo sheet; `null` leaves the camera out (the web has no
  /// reader).
  final VoidCallback? onOpenCamera;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.control);
    return Material(
      color: AppColors.surfacePrimary,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: AppColors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.lg,
              right: AppSpacing.xs,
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
                    style: AppTextStyles.body.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ),
                if (onOpenCamera case final openCamera?) ...<Widget>[
                  const SizedBox(width: AppSpacing.xs),
                  AppIconButton(
                    key: const ValueKey<String>('home-camera-button'),
                    icon: AppIconAsset.camera,
                    tooltip: '사진으로 찾기',
                    size: AppIconButtonSize.compact,
                    tone: AppIconButtonTone.ink,
                    onPressed: openCamera,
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

/// The camera icon's sheet: a frosted glass panel with a drag handle and
/// the photo ways in, each closing the sheet before it opens its flow.
class _FindSheet extends StatelessWidget {
  const _FindSheet({required this.onScanCamera, required this.onFindInPhoto});

  final VoidCallback? onScanCamera;
  final VoidCallback? onFindInPhoto;

  void _choose(BuildContext context, VoidCallback? open) {
    Navigator.of(context).pop();
    open?.call();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenX,
        0,
        AppSpacing.screenX,
        AppSpacing.lg,
      ),
      child: AppGlass(
        key: const ValueKey<String>('home-camera-sheet'),
        drawn: true,
        radius: AppFindSheet.radius,
        tint: AppFindSheet.fill,
        border: AppFindSheet.edge,
        shadow: AppFindSheet.shadow,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.s10,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.espresso.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                HomeScreen.findSheetTitle,
                textAlign: TextAlign.center,
                style: AppTextStyles.sheetTitle.copyWith(fontSize: 18),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (onScanCamera case final open?)
                _FindOption(
                  key: const ValueKey<String>('home-scan-camera'),
                  icon: AppIconAsset.camera,
                  label: HomeScreen.scanCameraLabel,
                  note: HomeScreen.scanCameraNote,
                  onPressed: () => _choose(context, open),
                ),
              if (onScanCamera != null && onFindInPhoto != null)
                const SizedBox(height: AppSpacing.sm),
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
      ),
    ),
  );
}

/// One way in on the photo sheet: its icon in a sand box, its name and
/// what it is for, and the chevron that says it opens.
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
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.compactCard);
    return Semantics(
      button: true,
      label: '$label, $note',
      excludeSemantics: true,
      child: Material(
        color: AppFindSheet.optionFill,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: AppFindSheet.optionEdge),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: AppSizes.optionIconBox,
                  height: AppSizes.optionIconBox,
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
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        label,
                        style: AppTextStyles.menuItemTitle.copyWith(
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(note, style: AppTextStyles.caption),
                    ],
                  ),
                ),
                const AppIcon(
                  AppIconAsset.next,
                  size: AppSizes.iconSm,
                  color: AppColors.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The one-line 술결 card banner: 결이 beside the member's taste nickname,
/// opening the member's cards. Without a nickname it invites them in plain
/// words.
class _GyeolTasteBanner extends StatelessWidget {
  const _GyeolTasteBanner({
    required this.nickname,
    required this.onPressed,
    super.key,
  });

  final String? nickname;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final trimmed = nickname?.trim();
    final title = trimmed == null || trimmed.isEmpty
        ? HomeScreen.tasteCardFallback
        : trimmed;
    return Material(
      color: AppColors.warmSandSoft,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.compactCard)),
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
                'assets/mascot/gyeol_hero.png',
                key: const ValueKey<String>('home-gyeol-mascot'),
                height: 64,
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
                    Text(
                      title,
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
