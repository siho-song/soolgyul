import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPicker;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../design/app_layout.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../design/start_flow_tokens.dart';
import '../../../../navigation/app_router.dart';
import '../../../../widgets/app_button.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_selection_mark.dart';
import '../../../../widgets/app_sheet.dart';
import '../../../../widgets/app_snack_bar.dart';
import '../../../../widgets/kept_text.dart';
import '../../../profile/data/account_completion_draft.dart';
import '../../../profile/data/nickname_check.dart';
import '../../../profile/data/nickname_rule.dart';
import '../../../profile/data/profile_setup_draft.dart';
import '../widgets/onboarding_buttons.dart';

/// What the setup asks, a page each, in the order it asks.
enum ProfileSetupStep { name, birthday, gender }

/// What the agreements sheet draws: the checks and whether a save is running.
typedef _AgreementsShown = ({AccountCompletionDraft account, bool submitting});

/// One agreement row's change, applied to the draft as it is when pressed.
typedef _AgreementChange =
    AccountCompletionDraft Function(AccountCompletionDraft draft);

/// The post-login setup: the name, the birthday and the gender, a page each,
/// and the agreements in a sheet over the last, whose start button saves everything
/// together. A save that fails leaves the sheet open, its button ready for
/// another press, and says so at the bottom over the sheet. [step] is the
/// page shown, which the header's bar and its back share.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({
    required this.step,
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

  final ValueNotifier<ProfileSetupStep> step;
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
  final _nicknameFocus = FocusNode();
  late final _nickname = TextEditingController(
    text: widget.profileDraft.displayName,
  );

  /// Runs while a one-letter name sits untouched; when it ends, a notice
  /// over 다음 says why 다음 stays off.
  Timer? _shortNameWait;
  static const _shortNameWaitTime = Duration(milliseconds: 1500);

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

  /// The agreements sheet is a route of its own, which this page's rebuild
  /// does not reach: it draws what this holds.
  late final _agreementsShown = ValueNotifier<_AgreementsShown>(_agreementsNow);
  bool _agreementsOpen = false;

  /// The sheet's start button was pressed and its save is not over.
  bool _saveAsked = false;

  /// The agreements sheet, measured so a notice can rest on its top edge.
  final _sheetKey = GlobalKey();

  /// The bar 다음 sits in, measured so a notice can rest over it.
  final _nextBarKey = GlobalKey();

  double get _nextBarHeight => _nextBarKey.currentContext?.size?.height ?? 0;

  /// How far the open sheet's top edge is from the screen's bottom; 0 with
  /// no sheet open.
  double get _sheetHeight {
    final box = _sheetKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return 0;
    return MediaQuery.sizeOf(context).height -
        box.localToGlobal(Offset.zero).dy;
  }

  _AgreementsShown get _agreementsNow =>
      (account: widget.accountDraft, submitting: widget.submitting);

  ProfileSetupStep get _step => widget.step.value;

  String get _name => widget.profileDraft.displayName;

  bool get _nameReady =>
      widget.profileDraft.hasValidDisplayName && !_taken.isTaken(_name);

  bool get _birthdayReady =>
      widget.accountDraft.hasEligibleBirthYear &&
      widget.accountDraft.birthDate != null;

  bool get _ready => switch (_step) {
    ProfileSetupStep.name => _nameReady,
    ProfileSetupStep.birthday => _birthdayReady,
    ProfileSetupStep.gender => widget.accountDraft.gender != null,
  };

  @override
  void initState() {
    super.initState();
    widget.step.addListener(_stepChanged);
  }

  void _stepChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant ProfileSetupScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.step != widget.step) {
      oldWidget.step.removeListener(_stepChanged);
      widget.step.addListener(_stepChanged);
    }
    // A name filled in from the account after the page opened.
    if (_nickname.text.isEmpty && _name.isNotEmpty) _nickname.text = _name;
    // A save that was asked for and is over with this page still here did
    // not go through; the notice goes over the sheet, which covers where
    // the page's would rest.
    if (_saveAsked && !widget.submitting) {
      _saveAsked = false;
      if (isNicknameTaken(widget.saveError)) {
        _backToTakenName();
      } else {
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
    }
    if (!_agreementsOpen) return;
    // The sheet may not be rebuilt while this page builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _agreementsShown.value = _agreementsNow;
    });
  }

  /// The name was taken meanwhile: told under its field, so the sheet closes
  /// and the name's page comes back.
  void _backToTakenName() {
    _taken.markTaken(_name);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_agreementsOpen) Navigator.of(context).pop();
      widget.step.value = ProfileSetupStep.name;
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

  Future<bool> _mayLeave() async => !widget.submitting;

  void _stopGuardingLeave() {
    if (_router?.leaveGuard == _mayLeave) _router?.leaveGuard = null;
  }

  @override
  void dispose() {
    _stopGuardingLeave();
    widget.step.removeListener(_stepChanged);
    _agreementsShown.dispose();
    _shortNameWait?.cancel();
    _taken.dispose();
    _nicknameFocus.dispose();
    _nickname.dispose();
    super.dispose();
  }

  /// Whether the name is holding 다음 off for being under two letters.
  bool get _nameTooShort =>
      _step == ProfileSetupStep.name &&
      _name.characters.length < ProfileSetupDraft.minimumDisplayNameLength;

  void _tell(String notice) =>
      showAppSnackBar(context, notice, liftBy: _nextBarHeight);

  /// A name typed down to one letter and left there is told, once the
  /// typing has stopped for a moment.
  void _waitOnShortName(String displayName) {
    _shortNameWait?.cancel();
    if (displayName.trim().characters.length != 1) return;
    _shortNameWait = Timer(_shortNameWaitTime, () {
      if (mounted && !widget.submitting && _nameTooShort) {
        _tell(nicknameTooShortNotice);
      }
    });
  }

  /// 다음 pressed while it is off: a name under two letters is the one
  /// reason a member cannot see, so it is said.
  void _nextWhileOff() {
    if (widget.submitting || !_nameTooShort) return;
    _shortNameWait?.cancel();
    _tell(nicknameTooShortNotice);
  }

  /// 다음: the next question, and the agreements after the last.
  void _showNext() {
    if (!_ready) return;
    if (_step == ProfileSetupStep.values.last) {
      unawaited(_openAgreements());
      return;
    }
    if (_step == ProfileSetupStep.name && _name.contains(nicknameLooseJamo)) {
      _tell(nicknameLooseJamoNotice);
      return;
    }
    _nicknameFocus.unfocus();
    widget.step.value = ProfileSetupStep.values[_step.index + 1];
  }

  /// The sheet's start button. [ProfileSetupScreen.submitting] is true from
  /// this call until the save ends.
  void _start() {
    _saveAsked = true;
    hideAppNoticeOnTop();
    widget.onComplete();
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
            onChanged: (change) =>
                widget.onAccountChanged(change(widget.accountDraft)),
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
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (!AppLayout.isViewportReady(constraints)) {
        return const SizedBox.shrink();
      }
      final sides = AppScreenLayout.fromConstraints(
        constraints,
      ).horizontalPadding;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                sides,
                AppSpacing.massive,
                sides,
                AppSpacing.lg,
              ),
              child: switch (_step) {
                ProfileSetupStep.name => _namePage(),
                ProfileSetupStep.birthday => _birthdayPage(),
                ProfileSetupStep.gender => _genderPage(),
              },
            ),
          ),
          SafeArea(
            key: _nextBarKey,
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                sides,
                AppSpacing.sm,
                sides,
                AppSpacing.xl,
              ),
              // An off 다음 takes no press itself; the press lands here.
              child: GestureDetector(
                key: const ValueKey<String>('profile-setup-next-off'),
                onTap: _nextWhileOff,
                child: OnboardingPrimaryButton(
                  key: const ValueKey<String>('profile-setup-next-button'),
                  // The sheet may be closed while its save still runs.
                  label: widget.submitting ? '가입하는 중...' : '다음',
                  onPressed: !_ready || widget.submitting ? null : _showNext,
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _asking(String title, String note, Widget answer) => Column(
    key: ValueKey<ProfileSetupStep>(_step),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      KeptText(title, textAlign: TextAlign.center, style: StartFlow.title),
      const SizedBox(height: AppSpacing.sm),
      KeptText(note, textAlign: TextAlign.center, style: StartFlow.note),
      const SizedBox(height: AppSizes.minimumTapTarget + AppSpacing.lg),
      answer,
    ],
  );

  Widget _birthdayPage() => _asking(
    '생일을 알려 주세요',
    '만 19세 이상인지 확인할게요',
    _BirthdayWheels(
      chosen: widget.accountDraft.birthDate,
      onChanged: (date) {
        if (widget.submitting) return;
        widget.onAccountChanged(
          widget.accountDraft.copyWith(
            birthYear: date.year,
            birthMonth: date.month,
            birthDay: date.day,
          ),
        );
      },
    ),
  );

  Widget _genderPage() => _asking(
    '추천을 위해\n성별을 알려 주세요',
    '성별에 따라 추천하는 술이 달라져요',
    Row(
      children: <Widget>[
        for (final (gender, icon, word)
            in const <(ProfileGender, AppIconAsset, String)>[
              (ProfileGender.female, AppIconAsset.female, '여성'),
              (ProfileGender.male, AppIconAsset.male, '남성'),
              (ProfileGender.other, AppIconAsset.notSaid, '선택 안 함'),
            ]) ...<Widget>[
          if (gender != ProfileGender.female)
            const SizedBox(width: AppSpacing.s10),
          Expanded(
            child: _GenderChoice(
              key: ValueKey<String>('gender-${gender.name}'),
              icon: icon,
              word: word,
              selected: widget.accountDraft.gender == gender,
              onTap: () {
                if (widget.submitting) return;
                widget.onAccountChanged(
                  widget.accountDraft.copyWith(gender: gender),
                );
              },
            ),
          ),
        ],
      ],
    ),
  );

  /// The line under the name: only for a name someone else has, or one a
  /// vowel's dot of the 천지인 keyboard was left in, once 완료 is pressed
  /// over it.
  String? get _nicknameError => _nameRefused
      ? '한글, 영문, 숫자만 사용할 수 있어요.'
      : _taken.isTaken(_name)
      ? nicknameTakenNotice
      : null;

  Widget _namePage() {
    final error = _nicknameError;
    UnderlineInputBorder line(Color color) =>
        UnderlineInputBorder(borderSide: BorderSide(color: color, width: 2));
    return _asking(
      '어떤 이름으로\n불러 드릴까요?',
      '나중에 바꿀 수 있어요',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // More than twelve letters are not taken, so no count is shown. A
          // space or a mark is not let in; the dots a keyboard composes a
          // vowel through are, and a name left with one is explained under
          // the field.
          TextField(
            key: const ValueKey<String>('profile-setup-nickname-field'),
            controller: _nickname,
            focusNode: _nicknameFocus,
            enabled: !widget.submitting,
            // The only thing to do on a fresh page is to type the name.
            autofocus: _name.isEmpty,
            textAlign: TextAlign.center,
            textInputAction: TextInputAction.done,
            style: StartFlow.nameField,
            cursorColor: AppColors.inputCursor,
            inputFormatters: <TextInputFormatter>[
              nicknameInput,
              LengthLimitingTextInputFormatter(
                ProfileSetupDraft.maximumDisplayNameLength,
              ),
            ],
            decoration: InputDecoration(
              hintText: '닉네임',
              hintStyle: StartFlow.nameField.copyWith(
                fontWeight: FontWeight.w600,
                color: StartFlow.nameHint,
              ),
              filled: false,
              contentPadding: const EdgeInsets.symmetric(
                vertical: AppSpacing.s14,
              ),
              enabledBorder: line(
                error == null ? StartFlow.fieldLine : AppColors.statusError,
              ),
              disabledBorder: line(StartFlow.fieldLine),
              focusedBorder: line(
                error == null ? AppColors.actionPrimary : AppColors.statusError,
              ),
            ),
            onSubmitted: (name) {
              if (name.contains(nicknameBeingTyped)) {
                setState(() => _nameRefused = true);
              } else {
                _showNext();
              }
            },
            onChanged: (displayName) {
              if (_nameRefused) setState(() => _nameRefused = false);
              widget.onProfileChanged(
                widget.profileDraft.copyWith(displayName: displayName),
              );
              _waitOnShortName(displayName);
              _taken.typed(displayName);
            },
          ),
          const SizedBox(height: AppSpacing.md),
          if (error != null)
            Text(
              error,
              key: const ValueKey<String>('profile-setup-nickname-feedback'),
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(
                color: AppColors.statusError,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}

/// How far the setup is, at the header's centre.
class ProfileSetupStepBar extends StatelessWidget {
  const ProfileSetupStepBar({required this.step, super.key});

  final ValueNotifier<ProfileSetupStep> step;

  static const _height = 4.0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: step,
    builder: (context, shown, _) => Semantics(
      label: '${ProfileSetupStep.values.length}단계 중 ${shown.index + 1}단계',
      child: Row(
        children: <Widget>[
          for (final part in ProfileSetupStep.values) ...<Widget>[
            if (part.index > 0) const SizedBox(width: AppSpacing.s6),
            Expanded(
              child: AnimatedContainer(
                duration: AppDurations.standard,
                height: _height,
                decoration: BoxDecoration(
                  color: part.index <= shown.index
                      ? AppColors.actionPrimary
                      : AppQuestionColors.stepAhead,
                  borderRadius: BorderRadius.circular(AppRadii.chip),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// The birthday as three wheels: year, month and day. The years end with the
/// one the youngest member was born in. Nothing is answered until a wheel
/// is turned; the day wheel ends with the month's last day.
class _BirthdayWheels extends StatefulWidget {
  const _BirthdayWheels({required this.chosen, required this.onChanged});

  final DateTime? chosen;
  final ValueChanged<DateTime> onChanged;

  @override
  State<_BirthdayWheels> createState() => _BirthdayWheelsState();
}

class _BirthdayWheelsState extends State<_BirthdayWheels> {
  static const _firstYear = 1940;

  late final _lastYear = AccountCompletionDraft.latestEligibleBirthYear();
  late var _year = (widget.chosen?.year ?? 1998).clamp(_firstYear, _lastYear);
  late var _month = widget.chosen?.month ?? 6;
  late var _day = widget.chosen?.day ?? 15;

  late final _years = FixedExtentScrollController(
    initialItem: _year - _firstYear,
  );
  late final _months = FixedExtentScrollController(initialItem: _month - 1);
  late final _days = FixedExtentScrollController(initialItem: _day - 1);

  int get _daysInMonth => DateTime(_year, _month + 1, 0).day;

  @override
  void dispose() {
    _years.dispose();
    _months.dispose();
    _days.dispose();
    super.dispose();
  }

  void _turn(VoidCallback change) {
    setState(change);
    if (_day > _daysInMonth) _day = _daysInMonth;
    widget.onChanged(DateTime(_year, _month, _day));
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14),
    child: Row(
      children: <Widget>[
        Expanded(
          flex: 5,
          child: _Wheel(
            key: const ValueKey<String>('birth-year-wheel'),
            unit: '년',
            controller: _years,
            first: _firstYear,
            count: _lastYear - _firstYear + 1,
            value: _year,
            onChanged: (year) => _turn(() => _year = year),
          ),
        ),
        const SizedBox(width: AppSpacing.s14),
        Expanded(
          flex: 4,
          child: _Wheel(
            key: const ValueKey<String>('birth-month-wheel'),
            unit: '월',
            controller: _months,
            first: 1,
            count: DateTime.monthsPerYear,
            value: _month,
            onChanged: (month) => _turn(() => _month = month),
          ),
        ),
        const SizedBox(width: AppSpacing.s14),
        Expanded(
          flex: 4,
          child: _Wheel(
            key: const ValueKey<String>('birth-day-wheel'),
            unit: '일',
            controller: _days,
            first: 1,
            count: _daysInMonth,
            value: _day,
            onChanged: (day) => _turn(() => _day = day),
          ),
        ),
      ],
    ),
  );
}

/// One of the gender's answers: its mark over its word.
class _GenderChoice extends StatelessWidget {
  const _GenderChoice({
    required this.icon,
    required this.word,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final AppIconAsset icon;
  final String word;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.actionPrimary : AppColors.textSecondary;
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.selectedSoft : AppColors.surfacePrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.compactCard),
          side: selected
              ? const BorderSide(color: AppColors.actionPrimary, width: 1.5)
              : const BorderSide(color: AppColors.borderSubtle),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: StartFlow.genderChoice,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                AppIcon(icon, size: StartFlow.genderMark, color: color),
                const SizedBox(height: AppSpacing.md),
                Text(
                  word,
                  maxLines: 1,
                  style: StartFlow.agreement.copyWith(
                    color: color,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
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

class _Wheel extends StatelessWidget {
  const _Wheel({
    required this.unit,
    required this.controller,
    required this.first,
    required this.count,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String unit;
  final FixedExtentScrollController controller;
  final int first;
  final int count;
  final int value;
  final ValueChanged<int> onChanged;

  void _step(int by) => controller.animateToItem(
    value - first + by,
    duration: AppDurations.standard,
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) => Semantics(
    label: '태어난 $unit',
    value: '$value$unit',
    increasedValue: value < first + count - 1 ? '${value + 1}$unit' : null,
    decreasedValue: value > first ? '${value - 1}$unit' : null,
    onIncrease: value < first + count - 1 ? () => _step(1) : null,
    onDecrease: value > first ? () => _step(-1) : null,
    excludeSemantics: true,
    child: SizedBox(
      height: StartFlow.wheelRow * 3,
      child: CupertinoPicker.builder(
        scrollController: controller,
        itemExtent: StartFlow.wheelRow,
        diameterRatio: 8,
        squeeze: 1,
        selectionOverlay: const DecoratedBox(
          decoration: BoxDecoration(
            border: Border.symmetric(
              horizontal: BorderSide(color: StartFlow.fieldLine),
            ),
          ),
        ),
        onSelectedItemChanged: (index) => onChanged(first + index),
        childCount: count,
        itemBuilder: (context, index) => Center(
          child: Text(
            '${first + index}$unit',
            maxLines: 1,
            style: first + index == value
                ? StartFlow.wheelChosen
                : StartFlow.wheel,
          ),
        ),
      ),
    ),
  );
}

/// The agreements, asked in a sheet over the birthday. The start button is
/// live once the required ones are checked; while the save runs nothing in
/// the sheet can be pressed again.
class _AgreementsSheet extends StatelessWidget {
  const _AgreementsSheet({
    required this.account,
    required this.submitting,
    required this.onChanged,
    required this.onStart,
    required this.onOpenTerms,
    required this.onOpenPrivacy,
    super.key,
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
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: appSheetPadding(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _AgreementRow(
            key: const ValueKey<String>('all-agreements-row'),
            label: '모두 동의할게요',
            // Checked only when every row is, the 선택 one too.
            value: account.hasRequiredAgreements && account.marketingOptIn,
            onChanged: _agreement(
              (draft, value) => draft.withAllAgreements(value),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _AgreementRow(
            key: const ValueKey<String>('adult-agreement-row'),
            tag: '필수',
            label: '만 19세 이상이에요',
            value: account.adultAgeConfirmed,
            onChanged: _agreement(
              (draft, value) => draft.copyWith(adultAgeConfirmed: value),
            ),
          ),
          _AgreementRow(
            key: const ValueKey<String>('terms-agreement-row'),
            tag: '필수',
            label: '서비스 이용약관',
            value: account.termsAccepted,
            onChanged: _agreement(
              (draft, value) => draft.copyWith(termsAccepted: value),
            ),
            onOpenDocument: onOpenTerms,
            documentName: '서비스 이용약관 보기',
          ),
          _AgreementRow(
            key: const ValueKey<String>('privacy-agreement-row'),
            tag: '필수',
            label: '개인정보 수집 및 이용',
            value: account.privacyAccepted,
            onChanged: _agreement(
              (draft, value) => draft.copyWith(privacyAccepted: value),
            ),
            onOpenDocument: onOpenPrivacy,
            documentName: '개인정보 처리방침 보기',
          ),
          _AgreementRow(
            key: const ValueKey<String>('marketing-agreement-row'),
            tag: '선택',
            label: '광고성 정보 알림 받기',
            value: account.marketingOptIn,
            onChanged: _agreement(
              (draft, value) => draft.copyWith(marketingOptIn: value),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            key: const ValueKey<String>('complete-signup-button'),
            label: submitting ? '가입하는 중...' : '동의하고 시작하기',
            onPressed: account.hasRequiredAgreements && !submitting
                ? onStart
                : null,
            size: AppButtonSize.sheet,
          ),
        ],
      ),
    ),
  );
}

/// One agreement: its check, whether it must be agreed to, its words and
/// the way to its document. Without a [tag] it is the row that agrees to
/// all, in a box of its own.
class _AgreementRow extends StatelessWidget {
  const _AgreementRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.tag,
    this.onOpenDocument,
    this.documentName,
    super.key,
  });

  final String label;
  final String? tag;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final VoidCallback? onOpenDocument;

  /// What the screen reader calls the button that opens the document.
  final String? documentName;

  @override
  Widget build(BuildContext context) {
    final tag = this.tag;
    final radius = BorderRadius.circular(AppRadii.compactCard);
    final check = Semantics(
      checked: value,
      enabled: onChanged != null,
      label: tag == null ? label : '$tag $label',
      onTap: onChanged == null ? null : () => onChanged!(!value),
      excludeSemantics: true,
      child: InkWell(
        borderRadius: radius,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Padding(
          padding: const EdgeInsets.only(left: AppSpacing.lg),
          child: Row(
            children: <Widget>[
              AppSelectionMark(selected: value),
              const SizedBox(width: AppSpacing.s10),
              if (tag != null) ...<Widget>[
                Text(
                  tag,
                  style: tag == '필수'
                      ? StartFlow.agreementTag
                      : StartFlow.agreementTag.copyWith(
                          color: AppColors.textTertiary,
                          fontWeight: FontWeight.w600,
                        ),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              Expanded(
                child: Text(
                  label,
                  style: tag == null
                      ? StartFlow.agreementAll
                      : StartFlow.agreement,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (tag == null) {
      return SizedBox(
        height: 60,
        child: Material(
          color: value ? AppColors.selectedSoft : StartFlow.agreeAll,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: value
                ? const BorderSide(color: AppColors.actionPrimary, width: 1.5)
                : BorderSide.none,
          ),
          child: check,
        ),
      );
    }
    return SizedBox(
      height: AppSizes.headerButton,
      child: Row(
        children: <Widget>[
          Expanded(child: check),
          if (onOpenDocument != null)
            Tooltip(
              message: documentName,
              child: TextButton(
                onPressed: onOpenDocument,
                child: Text(
                  '보기',
                  semanticsLabel: documentName,
                  style: StartFlow.agreementOpen,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
