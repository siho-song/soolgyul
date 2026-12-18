import 'dart:async';

import '../../../../widgets/app_picker_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../design/app_layout.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../navigation/app_router.dart';
import '../../../../widgets/app_button.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_sheet.dart';
import '../../../../widgets/app_text_field.dart';
import '../../../profile/data/account_completion_draft.dart';
import '../../../profile/data/drink_interest_catalog.dart';
import '../../../profile/data/nickname_check.dart';
import '../../../profile/data/nickname_rule.dart';
import '../../../profile/data/profile_setup_draft.dart';
import '../widgets/onboarding_actions.dart';
import '../widgets/onboarding_buttons.dart';
import 'birth_date_input.dart';
import '../../../../widgets/app_snack_bar.dart';

/// What the setup page asks, in the order it asks.
enum _SetupStep { nickname, basicInfo, interests }

/// What the agreements sheet draws: the checks and whether a save is running.
typedef _AgreementsShown = ({AccountCompletionDraft account, bool submitting});

/// One agreement row's change, applied to the draft as it is when pressed.
typedef _AgreementChange =
    AccountCompletionDraft Function(AccountCompletionDraft draft);

/// The post-login setup page. It asks one thing at a time: the nickname
/// first, then birth date and gender, then drink interests. The one being
/// asked is on top, under no heading; the ones already answered move
/// down under it, the newest first, and can still be changed. After the
/// last, 다음 opens the agreements in a sheet, whose start button saves
/// everything together. A save that fails leaves the sheet open, its button
/// ready for another press, and says so at the bottom over the sheet.
/// How long a one-letter name sits before the member is told it takes two.
const Duration _shortNameWaitTime = Duration(milliseconds: 1500);

class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({
    required this.profileDraft,
    required this.onProfileChanged,
    required this.accountDraft,
    required this.onAccountChanged,
    required this.onComplete,
    required this.onOpenTerms,
    required this.onOpenPrivacy,
    this.submitting = false,
    this.saveError,
    this.onCheckNickname,
    super.key,
  });

  final ProfileSetupDraft profileDraft;
  final ValueChanged<ProfileSetupDraft> onProfileChanged;
  final AccountCompletionDraft accountDraft;
  final ValueChanged<AccountCompletionDraft> onAccountChanged;
  final VoidCallback onComplete;
  final VoidCallback onOpenTerms;
  final VoidCallback onOpenPrivacy;
  final bool submitting;

  /// What the last save failed with, when the flow knows: a connection
  /// failure is then told as one.
  final Object? saveError;

  /// Asks whether a typed nickname is free; null asks nothing.
  final NicknameChecker? onCheckNickname;

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final FocusNode _nicknameFocus = FocusNode();
  final FocusNode _birthFocus = FocusNode();

  /// Runs while a one-letter name sits untouched; when it ends, a notice
  /// over 다음 says why 다음 stays off.
  Timer? _shortNameWait;

  /// What is wrong with the birth date typed in full: one under nineteen.
  /// Nothing while it is being typed; a month or day that cannot be is not
  /// let in at all.
  String? _birthError;

  /// 완료 was pressed over a name a vowel's dot was left in.
  bool _nameRefused = false;

  /// The names someone else has, from the check as the name is typed and
  /// from a save that was refused.
  late final _taken = NicknameTakenCheck(
    check: widget.onCheckNickname,
    onChanged: () {
      if (mounted) setState(() {});
    },
  );
  final _nicknameKey = GlobalKey();
  final ScrollController _answers = ScrollController();

  /// The step being asked, at the top of the page; the ones before it are
  /// under it.
  late _SetupStep _asked = _stepAtOpen();

  /// Steps shown from the start are simply there; later ones fade in.
  late final _SetupStep _askedAtOpen = _asked;

  /// The agreements sheet is a route of its own, which this page's rebuild
  /// does not reach: it draws what this holds.
  late final ValueNotifier<_AgreementsShown> _agreementsShown =
      ValueNotifier<_AgreementsShown>(_agreementsNow);
  bool _agreementsOpen = false;

  /// The sheet's start button was pressed and its save is not over.
  bool _saveAsked = false;

  /// The agreements sheet, measured so a notice can rest on its top edge.
  final _sheetKey = GlobalKey();

  /// The bar 다음 sits in, measured so a notice can rest over it.
  final _nextBarKey = GlobalKey();

  /// How far the open sheet's top edge is from the screen's bottom; 0 with
  /// no sheet open.
  double get _sheetHeight {
    final box = _sheetKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return 0;
    return MediaQuery.sizeOf(context).height -
        box.localToGlobal(Offset.zero).dy;
  }

  _AgreementsShown get _agreementsNow =>
      (account: accountDraft, submitting: submitting);

  ProfileSetupDraft get profileDraft => widget.profileDraft;
  ValueChanged<ProfileSetupDraft> get onProfileChanged =>
      widget.onProfileChanged;
  AccountCompletionDraft get accountDraft => widget.accountDraft;
  ValueChanged<AccountCompletionDraft> get onAccountChanged =>
      widget.onAccountChanged;
  bool get submitting => widget.submitting;

  /// A page opened with answers already in its drafts starts where they
  /// stop: at the furthest step started, or at one before it that is still
  /// unanswered.
  _SetupStep _stepAtOpen() {
    final started = profileDraft.interestedDrinkTypes.isNotEmpty
        ? _SetupStep.interests
        : accountDraft.birthYear != null || accountDraft.gender != null
        ? _SetupStep.basicInfo
        : _SetupStep.nickname;
    return _SetupStep.values.firstWhere(
      (step) => step == started || !_answered(step),
    );
  }

  static bool _basicInfoAnswered(AccountCompletionDraft account) =>
      account.hasEligibleBirthYear &&
      account.birthDate != null &&
      account.hasGender;

  bool _answered(_SetupStep step) => switch (step) {
    _SetupStep.nickname =>
      profileDraft.hasValidDisplayName &&
          !_taken.isTaken(profileDraft.displayName),
    _SetupStep.basicInfo => _basicInfoAnswered(accountDraft),
    _SetupStep.interests => profileDraft.hasValidDrinkInterests,
  };

  /// Whether every step on screen is answered, so the next may show.
  bool get _shownAnswered =>
      _SetupStep.values.take(_asked.index + 1).every(_answered);

  @override
  void didUpdateWidget(covariant ProfileSetupScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Both pickers answered leaves nothing to press on that step.
    if (_asked == _SetupStep.basicInfo &&
        !_basicInfoAnswered(oldWidget.accountDraft) &&
        _shownAnswered) {
      _asked = _SetupStep.interests;
      _scrollToAsked();
    }
    // A save that was asked for and is over with this page still here did
    // not go through; the notice goes over the sheet, which covers where
    // the page's would rest.
    if (_saveAsked && !submitting && isNicknameTaken(widget.saveError)) {
      // The name was taken meanwhile: told under the name's field, which
      // the sheet over it must give way to.
      _saveAsked = false;
      _taken.markTaken(profileDraft.displayName);
      if (_agreementsOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _agreementsOpen) Navigator.of(context).pop();
        });
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final field = _nicknameKey.currentContext;
        if (mounted && field != null) {
          unawaited(Scrollable.ensureVisible(field));
        }
      });
    } else if (_saveAsked && !submitting) {
      _saveAsked = false;
      final failure = failureLine(
        widget.saveError,
        '프로필 설정을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.',
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          showAppNoticeOnTop(context, failure, liftBy: _sheetHeight);
        }
      });
    }
    if (!_agreementsOpen) return;
    // The sheet may not be rebuilt while this page builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _agreementsShown.value = _agreementsNow;
    });
  }

  AppRouter? _router;

  /// The header's back and the system back ask here first: while the
  /// sign-up is being saved the page stays, and with it what the save ends
  /// in (home, or what went wrong).
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = AppRouterScope.maybeOf(context);
    if (router == _router) return;
    _stopGuardingLeave();
    _router = router?..leaveGuard = _mayLeave;
  }

  Future<bool> _mayLeave() async => !submitting;

  void _stopGuardingLeave() {
    if (_router?.leaveGuard == _mayLeave) _router?.leaveGuard = null;
  }

  @override
  void dispose() {
    _stopGuardingLeave();
    _agreementsShown.dispose();
    _answers.dispose();
    _shortNameWait?.cancel();
    _taken.dispose();
    _nicknameFocus.dispose();
    _birthFocus.dispose();
    super.dispose();
  }

  /// Whether the name is the step holding 다음 off for being under two
  /// letters.
  bool get _nameTooShort =>
      profileDraft.displayName.characters.length <
      ProfileSetupDraft.minimumDisplayNameLength;

  /// Says over 다음 that a name takes two letters.
  void _tellNameTooShort() => showAppSnackBar(
    context,
    nicknameTooShortNotice,
    liftBy: _nextBarKey.currentContext?.size?.height ?? 0,
  );

  /// A name typed down to one letter and left there is told, once the
  /// typing has stopped for a moment.
  void _waitOnShortName(String displayName) {
    _shortNameWait?.cancel();
    if (displayName.trim().characters.length != 1) return;
    _shortNameWait = Timer(_shortNameWaitTime, () {
      if (mounted && !submitting && _nameTooShort) _tellNameTooShort();
    });
  }

  /// 다음 pressed while it is off: a name under two letters is the one
  /// reason a member cannot see, so it is said.
  void _nextWhileOff() {
    if (submitting || _shownAnswered || !_nameTooShort) return;
    _shortNameWait?.cancel();
    _tellNameTooShort();
  }

  /// 다음: the next step appears on top, and after the last one the
  /// agreements open.
  void _showNext() {
    if (!_shownAnswered) return;
    // The name can still be changed on a later step; one with a consonant
    // or vowel standing alone goes no further, and a notice over 다음 says
    // why.
    if (profileDraft.displayName.contains(nicknameLooseJamo)) {
      showAppSnackBar(
        context,
        nicknameLooseJamoNotice,
        liftBy: _nextBarKey.currentContext?.size?.height ?? 0,
      );
      return;
    }
    _nicknameFocus.unfocus();
    if (_asked == _SetupStep.values.last) {
      unawaited(_openAgreements());
      return;
    }
    setState(() => _asked = _SetupStep.values[_asked.index + 1]);
    _scrollToAsked();
    // The birth date is the first thing to answer there: the keyboard comes
    // up on it without a press.
    if (_asked == _SetupStep.basicInfo && accountDraft.birthDate == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _birthFocus.requestFocus();
      });
    }
  }

  /// The sheet's start button. [ProfileSetupScreen.submitting] is true from
  /// this call until the save ends.
  void _start() {
    _saveAsked = true;
    hideAppNoticeOnTop();
    widget.onComplete();
  }

  /// The step that appeared is the first on the page: scrolls to its top.
  void _scrollToAsked() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_answers.hasClients) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _answers.jumpTo(0);
      } else {
        _answers.animateTo(
          0,
          duration: AppDurations.slow,
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// Opens the agreements over the page. Closed without starting, it leaves
  /// the page as it was and keeps its checks for the next time.
  Future<void> _openAgreements() async {
    if (_agreementsOpen) return;
    _agreementsOpen = true;
    _agreementsShown.value = _agreementsNow;
    await showAppSheet<void>(
      context: context,
      builder: (context) => ValueListenableBuilder<_AgreementsShown>(
        valueListenable: _agreementsShown,
        // Nor does the sheet close by the system back or a tap beside it.
        builder: (context, shown, _) => PopScope<Object?>(
          canPop: !shown.submitting,
          child: _AgreementsSheet(
            key: _sheetKey,
            account: shown.account,
            submitting: shown.submitting,
            // From the page's own draft: two rows pressed within one frame
            // both count.
            onChanged: (change) => onAccountChanged(change(accountDraft)),
            onStart: _start,
            onOpenTerms: () => widget.onOpenTerms(),
            onOpenPrivacy: () => widget.onOpenPrivacy(),
          ),
        ),
      ),
    );
    _agreementsOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!AppLayout.isViewportReady(constraints)) {
          return const SizedBox.shrink();
        }
        final layout = AppScreenLayout.fromConstraints(constraints);
        final gap = layout.availableContentWidth < 340 ? 8.0 : 10.0;
        final tileWidth = (layout.availableContentWidth - gap) / 2;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: SingleChildScrollView(
                controller: _answers,
                padding: EdgeInsets.fromLTRB(
                  layout.horizontalPadding,
                  AppSpacing.xl,
                  layout.horizontalPadding,
                  AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // The step being asked first, then the answered ones,
                    // the newest of them on top.
                    for (final step
                        in _SetupStep.values
                            .take(_asked.index + 1)
                            .toList()
                            .reversed)
                      _Appearing(
                        key: ValueKey<_SetupStep>(step),
                        animate: step.index > _askedAtOpen.index,
                        child: Padding(
                          padding: EdgeInsets.only(
                            bottom: step == _SetupStep.nickname
                                ? 0
                                : AppSpacing.xl,
                          ),
                          child: _section(step, gap, tileWidth),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SafeArea(
              key: _nextBarKey,
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  layout.horizontalPadding,
                  AppSpacing.sm,
                  layout.horizontalPadding,
                  AppSpacing.xl,
                ),
                // An off 다음 takes no press itself; the press lands here.
                child: GestureDetector(
                  key: const ValueKey<String>('profile-setup-next-off'),
                  onTap: _nextWhileOff,
                  child: OnboardingPrimaryButton(
                    key: const ValueKey<String>('profile-setup-next-button'),
                    // The sheet may be closed while its save still runs.
                    label: submitting ? '가입하는 중...' : '다음',
                    onPressed: !_shownAnswered || submitting ? null : _showNext,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _section(_SetupStep step, double gap, double tileWidth) {
    Widget titled(Widget title, Widget answer) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        title,
        const SizedBox(height: AppSpacing.s10),
        answer,
      ],
    );
    return switch (step) {
      _SetupStep.nickname => titled(_sectionTitle('닉네임'), _nicknameField()),
      _SetupStep.basicInfo => titled(_sectionTitle('기본 정보'), _basicInfoRow()),
      _SetupStep.interests => titled(
        _sectionTitle('관심 주종', hint: '(여러 개 골라도 괜찮아요)'),
        _interestGrid(gap, tileWidth),
      ),
    };
  }

  Widget _sectionTitle(String title, {String? hint}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: <Widget>[
        Text(
          title,
          style: const AppTextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        if (hint != null) ...[
          const SizedBox(width: AppSpacing.s6),
          Text(
            hint,
            style: const AppTextStyle(
              fontSize: 12,
              color: AppColors.textTertiary,
            ),
          ),
        ],
      ],
    );
  }

  /// The line under the name, as in My Page's popup: nothing while the
  /// name is typed (다음 is off until it can be used), and only for a name a
  /// vowel's dot of the 천지인 keyboard was left in, once 완료 is pressed
  /// over it.
  String? get _nicknameError => _nameRefused
      ? '한글, 영문, 숫자만 사용할 수 있어요.'
      : _taken.isTaken(profileDraft.displayName)
      ? nicknameTakenNotice
      : null;

  Widget _nicknameField() {
    final error = _nicknameError;
    return Column(
      key: _nicknameKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // As My Page's nickname popup: more than twelve letters are not
        // taken, so no count is shown. A space or a mark is not let in;
        // the dots a keyboard composes a vowel through are, and a name left
        // with one is explained under the field.
        SizedBox(
          height: appPickerFieldHeight,
          child: AppTextField(
            key: const ValueKey<String>('profile-setup-nickname-field'),
            focusNode: _nicknameFocus,
            inputFormatters: <TextInputFormatter>[
              nicknameInput,
              LengthLimitingTextInputFormatter(
                ProfileSetupDraft.maximumDisplayNameLength,
              ),
            ],
            // The only thing to do on a fresh page is to type the name.
            autofocus: profileDraft.displayName.isEmpty,
            initialValue: profileDraft.displayName,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (name) {
              if (name.contains(nicknameBeingTyped)) {
                setState(() => _nameRefused = true);
              } else if (_asked == _SetupStep.nickname) {
                _showNext();
              }
            },
            hintText: '닉네임을 입력해 주세요',
            size: AppTextFieldSize.compact,
            enabled: !submitting,
            hasError: error != null,
            onChanged: (displayName) {
              if (_nameRefused) setState(() => _nameRefused = false);
              onProfileChanged(profileDraft.copyWith(displayName: displayName));
              _waitOnShortName(displayName);
              _taken.typed(displayName);
            },
          ),
        ),
        if (error != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            error,
            key: const ValueKey<String>('profile-setup-nickname-feedback'),
            style: AppTextStyles.body.copyWith(color: AppColors.statusError),
          ),
        ],
      ],
    );
  }

  Widget _interestGrid(double gap, double tileWidth) {
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: <Widget>[
        for (final option in drinkInterestOptions)
          SizedBox(
            width: tileWidth,
            child: OnboardingDrinkTile(
              label: option.label,
              picture: option.picture,
              horizontal: true,
              selected: profileDraft.interestedDrinkTypes.contains(
                option.value,
              ),
              onPressed: () {
                if (!submitting) {
                  onProfileChanged(
                    profileDraft.toggleDrinkInterest(option.value),
                  );
                }
              },
            ),
          ),
      ],
    );
  }

  Widget _basicInfoRow() {
    final error = _birthError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(flex: 13, child: _birthDateField()),
            const SizedBox(width: AppSpacing.s10),
            Expanded(flex: 7, child: _genderField()),
          ],
        ),
        if (error != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            error,
            key: const ValueKey<String>('birth-date-feedback'),
            style: AppTextStyles.body.copyWith(color: AppColors.statusError),
          ),
        ],
      ],
    );
  }

  /// The birth date typed as six digits, drawn as 97.10.02.
  Widget _birthDateField() => SizedBox(
    height: appPickerFieldHeight,
    child: AppTextField(
      key: const ValueKey<String>('birth-date-field'),
      focusNode: _birthFocus,
      initialValue: switch (accountDraft.birthDate) {
        final date? => birthDateText(date),
        null => null,
      },
      keyboardType: TextInputType.number,
      inputFormatters: <TextInputFormatter>[birthDateInput],
      textInputAction: TextInputAction.done,
      hintText: '990102',
      size: AppTextFieldSize.compact,
      hasError: _birthError != null,
      enabled: !submitting,
      onChanged: _birthDateTyped,
    ),
  );

  /// Keeps the typed date in the draft once all six digits are in, and says
  /// so when it is of someone under nineteen.
  void _birthDateTyped(String text) {
    final date = birthDateOfText(text);
    final account = date == null
        ? accountDraft.copyWith(clearBirthDate: true)
        : accountDraft.copyWith(
            birthYear: date.year,
            birthMonth: date.month,
            birthDay: date.day,
          );
    final complete = text.replaceAll('.', '').length == 6;
    setState(() {
      _birthError = !complete || date == null
          ? null
          : !account.hasEligibleBirthYear
          ? '만 19세 이상만 가입할 수 있어요.'
          : null;
    });
    onAccountChanged(account);
    // A whole, usable date leaves the field for the gender.
    if (_birthError == null && date != null) _birthFocus.unfocus();
  }

  Widget _genderField() {
    return SizedBox(
      height: appPickerFieldHeight,
      child: DropdownButtonFormField<ProfileGender>(
        key: const ValueKey<String>('gender-field'),
        initialValue: accountDraft.gender,
        isExpanded: true,
        style: const AppTextStyle(fontSize: 14, color: AppColors.textPrimary),
        icon: appPickerArrow,
        dropdownColor: AppColors.surfacePrimary,
        decoration: appPickerDecoration(hintText: '성별 선택'),
        items: const [
          DropdownMenuItem(value: ProfileGender.male, child: Text('남성')),
          DropdownMenuItem(value: ProfileGender.female, child: Text('여성')),
          DropdownMenuItem(value: ProfileGender.other, child: Text('선택 안 함')),
        ],
        onChanged: submitting
            ? null
            : (value) {
                if (value != null) {
                  onAccountChanged(accountDraft.copyWith(gender: value));
                }
              },
      ),
    );
  }
}

/// The agreements, asked in a sheet over the setup page once its questions
/// are answered. The start button is live once the required ones are
/// checked; while the save runs nothing in the sheet can be pressed again.
class _AgreementsSheet extends StatelessWidget {
  const _AgreementsSheet({
    required this.account,
    super.key,
    required this.submitting,
    required this.onChanged,
    required this.onStart,
    required this.onOpenTerms,
    required this.onOpenPrivacy,
  });

  final AccountCompletionDraft account;
  final bool submitting;

  final ValueChanged<_AgreementChange> onChanged;
  final VoidCallback onStart;
  final VoidCallback onOpenTerms;
  final VoidCallback onOpenPrivacy;

  ValueChanged<bool>? _agreement(
    AccountCompletionDraft Function(AccountCompletionDraft draft, bool value)
    change,
  ) =>
      submitting ? null : (value) => onChanged((draft) => change(draft, value));

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: appSheetPadding(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const AppSheetHeading(title: '약관에 동의해 주세요'),
          const SizedBox(height: AppSpacing.md),
          _AgreementRow(
            key: const ValueKey<String>('all-agreements-row'),
            label: '약관 전체 동의',
            // Checked only when every row is, the 선택 one too.
            value: account.hasRequiredAgreements && account.marketingOptIn,
            emphasized: true,
            onChanged: _agreement(
              (draft, value) => draft.withAllAgreements(value),
            ),
          ),
          const Divider(height: 1, color: AppColors.borderSubtle),
          _AgreementRow(
            key: const ValueKey<String>('adult-agreement-row'),
            label: '[필수] 만 19세 이상 성인 확인',
            value: account.adultAgeConfirmed,
            onChanged: _agreement(
              (draft, value) => draft.copyWith(adultAgeConfirmed: value),
            ),
          ),
          _AgreementRow(
            key: const ValueKey<String>('terms-agreement-row'),
            label: '[필수] 서비스 이용약관 동의',
            value: account.termsAccepted,
            onChanged: _agreement(
              (draft, value) => draft.copyWith(termsAccepted: value),
            ),
            onOpenDocument: onOpenTerms,
            documentName: '서비스 이용약관 보기',
          ),
          _AgreementRow(
            key: const ValueKey<String>('privacy-agreement-row'),
            label: '[필수] 개인정보 수집 및 이용 동의',
            value: account.privacyAccepted,
            onChanged: _agreement(
              (draft, value) => draft.copyWith(privacyAccepted: value),
            ),
            onOpenDocument: onOpenPrivacy,
            documentName: '개인정보 처리방침 보기',
          ),
          _AgreementRow(
            key: const ValueKey<String>('marketing-agreement-row'),
            label: '[선택] 광고성 정보 알림 받기',
            value: account.marketingOptIn,
            onChanged: _agreement(
              (draft, value) => draft.copyWith(marketingOptIn: value),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            key: const ValueKey<String>('complete-signup-button'),
            label: submitting ? '가입하는 중...' : '술결 시작하기',
            onPressed: account.hasRequiredAgreements && !submitting
                ? onStart
                : null,
            variant: AppButtonVariant.accent,
            size: AppButtonSize.sheet,
          ),
        ],
      ),
    );
  }
}

class _AgreementRow extends StatelessWidget {
  const _AgreementRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.emphasized = false,
    this.onOpenDocument,
    this.documentName,
    super.key,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool emphasized;
  final VoidCallback? onOpenDocument;

  /// What the screen reader calls the button that opens the document.
  final String? documentName;

  /// A screen reader hears the check box by the row's words, once; the row
  /// itself is no second button.
  @override
  Widget build(BuildContext context) {
    return InkWell(
      excludeFromSemantics: true,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          0,
          AppSpacing.xxs,
          0,
          AppSpacing.xxs,
        ),
        child: Row(
          children: <Widget>[
            Semantics(
              label: label,
              child: Checkbox(
                value: value,
                onChanged: onChanged == null
                    ? null
                    : (next) => onChanged!(next ?? false),
                activeColor: AppColors.actionPrimary,
              ),
            ),
            Expanded(
              child: ExcludeSemantics(
                child: Text(
                  label,
                  style: AppTextStyle(
                    fontSize: emphasized ? 15 : 14,
                    fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ),
            if (onOpenDocument != null)
              IconButton(
                onPressed: onOpenDocument,
                tooltip: documentName,
                icon: const AppIcon(
                  AppIconAsset.next,
                  color: AppColors.textTertiary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A step that was just asked for: it opens at the top of the page, moving
/// the answered ones down, and fades in while rising a little into its
/// place. With [animate] off, or reduced motion, it is simply there.
class _Appearing extends StatelessWidget {
  const _Appearing({required this.animate, required this.child, super.key});

  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!animate || MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: AppDurations.slow,
      curve: Curves.easeOut,
      builder: (context, shown, child) => ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: shown,
          child: Opacity(
            opacity: shown,
            child: Transform.translate(
              offset: Offset(0, (1 - shown) * AppSpacing.md),
              child: child,
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}
