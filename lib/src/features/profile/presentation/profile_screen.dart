import '../../../core/catalog/drink_type.dart';
import 'package:flutter/material.dart';
import '../../../design/app_feature_layouts.dart';
import '../../../design/app_layout.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_page_scroll_view.dart';
import '../../../widgets/business_info_footer.dart';
import 'drink_interest_sheet.dart';
import 'profile_destination.dart';
import '../../../widgets/main_tab_title.dart';
import '../../friends/data/friends_words.dart' show FriendsWords, ShareWords;
import '../data/profile_edit_words.dart';
import 'widgets/profile_menu_list.dart';
import 'widgets/profile_row.dart';

/// The 내 정보 tab: its title and the profile row (the face and nickname,
/// which open the profile page), the account's row for the drinks of
/// interest, the drawer of what was saved, and the settings. Only the photo
/// is read when the tab opens; the rest is already held by the app.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    required this.onNavigate,
    required this.onSaveInterests,
    required this.nickname,
    required this.interests,
    this.photoUrl,
    this.onLoadPhoto,
    this.onLoadProfile,
    super.key,
  });

  final ValueChanged<ProfileDestination> onNavigate;
  final DrinkInterestSaver onSaveInterests;
  final String nickname;
  final Set<DrinkType> interests;

  /// The member's own photo; null shows the initial face.
  final String? photoUrl;

  /// Reads the member's photo again; asked each time the tab opens.
  final VoidCallback? onLoadPhoto;

  /// Reads the nickname and drinks of interest again, and says so itself
  /// when it cannot; true once they are read. The nickname and 관심 주종
  /// rows ask it first while the profile is unread (the nickname is
  /// empty), so neither opens empty and saves that over the account.
  final Future<bool> Function()? onLoadProfile;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  /// The unread profile is being read for a row that was tapped.
  bool _loadingProfile = false;

  @override
  void initState() {
    super.initState();
    widget.onLoadPhoto?.call();
  }

  /// Runs [open] with the profile at hand: read first when it is not yet,
  /// and not opened at all when that read fails.
  Future<void> _openWithProfile(VoidCallback open) async {
    final load = widget.onLoadProfile;
    if (widget.nickname.isEmpty && load != null) {
      if (_loadingProfile) return;
      setState(() => _loadingProfile = true);
      final loaded = await load();
      if (!mounted) return;
      setState(() => _loadingProfile = false);
      if (!loaded) return;
      // What was read reaches this page with its next build; the editor
      // opens after it, on the values just read.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) open();
      });
      return;
    }
    open();
  }

  @override
  Widget build(BuildContext context) {
    final ProfileScreen(:nickname, :photoUrl, :onNavigate, :onSaveInterests) =
        widget;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!AppLayout.isViewportReady(constraints)) {
          return const SizedBox.shrink();
        }
        final layout = AppScreenLayout.fromConstraints(constraints);
        final page = AppPageScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: EdgeInsets.fromLTRB(
                  layout.horizontalPadding,
                  AppSpacing.lg,
                  layout.horizontalPadding,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const MainTabTitle(ProfileEditWords.tabTitle),
                    ProfileRow(
                      nickname: nickname,
                      photoUrl: photoUrl,
                      onPressed: () => _openWithProfile(
                        () => onNavigate(ProfileDestination.edit),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  layout.horizontalPadding,
                  ProfileLayoutSpacing.heroToContent,
                  layout.horizontalPadding,
                  ProfileLayoutSpacing.bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text('계정', style: AppTextStyles.sectionTitleSm),
                    const SizedBox(
                      height: ProfileLayoutSpacing.sectionToContent,
                    ),
                    ProfileMenuList(
                      items: <ProfileMenuItem>[
                        ProfileMenuItem(
                          key: const ValueKey<String>('profile-my-feed'),
                          icon: ProfileMenuIcon.myFeed,
                          title: FriendsWords.myFeedRow,
                          onPressed: () =>
                              onNavigate(ProfileDestination.myFeed),
                        ),
                        ProfileMenuItem(
                          key: const ValueKey<String>(
                            'profile-interest-settings',
                          ),
                          icon: ProfileMenuIcon.interests,
                          title: '관심 주종',
                          onPressed: () => _openWithProfile(
                            () => showDrinkInterestSheet(
                              context,
                              initialSelection: widget.interests,
                              onSave: onSaveInterests,
                            ),
                          ),
                        ),
                        ProfileMenuItem(
                          key: const ValueKey<String>('profile-friends'),
                          icon: ProfileMenuIcon.friends,
                          title: '내 친구 관리',
                          onPressed: () =>
                              onNavigate(ProfileDestination.friends),
                        ),
                      ],
                    ),
                    const SizedBox(height: ProfileLayoutSpacing.sectionGap),
                    Text('서랍', style: AppTextStyles.sectionTitleSm),
                    const SizedBox(
                      height: ProfileLayoutSpacing.sectionToContent,
                    ),
                    // A row is its icon, its name and the arrow: what it
                    // holds is seen by opening it.
                    ProfileMenuList(
                      items: <ProfileMenuItem>[
                        ProfileMenuItem(
                          icon: ProfileMenuIcon.savedDrinks,
                          title: ProfileEditWords.savedDrinksRow,
                          onPressed: () =>
                              onNavigate(ProfileDestination.savedDrinks),
                        ),
                        ProfileMenuItem(
                          key: const ValueKey<String>(
                            'profile-favorite-drinks',
                          ),
                          icon: ProfileMenuIcon.favoriteDrinks,
                          title: ShareWords.favoritesRow,
                          onPressed: () =>
                              onNavigate(ProfileDestination.favoriteDrinks),
                        ),
                        ProfileMenuItem(
                          icon: ProfileMenuIcon.glossary,
                          title: '나의 용어 사전',
                          onPressed: () =>
                              onNavigate(ProfileDestination.savedTerms),
                        ),
                      ],
                    ),
                    const SizedBox(height: ProfileLayoutSpacing.sectionGap),
                    Text('설정 및 지원', style: AppTextStyles.sectionTitleSm),
                    const SizedBox(
                      height: ProfileLayoutSpacing.sectionToContent,
                    ),
                    ProfileMenuList(
                      items: <ProfileMenuItem>[
                        ProfileMenuItem(
                          icon: ProfileMenuIcon.policy,
                          title: '설정',
                          onPressed: () =>
                              onNavigate(ProfileDestination.policy),
                        ),
                        ProfileMenuItem(
                          icon: ProfileMenuIcon.notice,
                          title: '공지사항',
                          onPressed: () =>
                              onNavigate(ProfileDestination.notice),
                        ),
                        ProfileMenuItem(
                          icon: ProfileMenuIcon.inquiry,
                          title: '문의하기',
                          onPressed: () =>
                              onNavigate(ProfileDestination.inquiry),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xxxl),
                    const BusinessInfoFooter(),
                  ],
                ),
              ),
            ],
          ),
        );
        return page;
      },
    );
  }
}
