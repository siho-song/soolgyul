import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:flutter/material.dart';
import 'package:soolgyul/src/core/ids.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/onboarding/presentation/auth/profile_setup_screen.dart';
import 'package:soolgyul/src/features/onboarding/presentation/widgets/onboarding_actions.dart';
import 'package:soolgyul/src/features/onboarding/presentation/widgets/onboarding_buttons.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_draft.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_gateway.dart';
import 'package:soolgyul/src/features/profile/data/nickname_check.dart';
import 'package:soolgyul/src/features/profile/data/profile_setup_draft.dart';
import 'package:soolgyul/src/widgets/app_button.dart';

import '../support/app_test_harness.dart';

final _validProfile = ProfileSetupDraft(
  displayName: '민지',
  interestedDrinkTypes: const {DrinkType.wine},
);

/// Pumps the setup screen with a valid profile around [initial] and returns
/// the account draft as the screen last reported it.
Future<AccountCompletionDraft Function()> pumpAccountSetup(
  WidgetTester tester,
  AccountCompletionDraft initial, {
  VoidCallback? onComplete,
}) async {
  var draft = initial;
  await pumpTestScreen(
    tester,
    StatefulBuilder(
      builder: (context, setState) => ProfileSetupScreen(
        profileDraft: _validProfile,
        onProfileChanged: (_) {},
        accountDraft: draft,
        onAccountChanged: (updated) => setState(() => draft = updated),
        onComplete: onComplete ?? () {},
        onOpenTerms: () {},
        onOpenPrivacy: () {},
      ),
    ),
  );
  return () => draft;
}

void main() {
  test('birth date validates leap days and sends date without timezone', () {
    final draft = const AccountCompletionDraft(
      birthYear: 2000,
      birthMonth: 2,
      birthDay: 29,
      gender: ProfileGender.female,
      adultAgeConfirmed: true,
      termsAccepted: true,
      privacyAccepted: true,
    );
    expect(draft.canComplete, isTrue);
    expect(draft.copyWith(birthYear: 2001).canComplete, isFalse);
    expect(draft.copyWith(birthMonth: 4, birthDay: 31).canComplete, isFalse);
    expect(draft.copyWith(clearBirthDate: true).canComplete, isFalse);
    final request = CompleteAccountRequest.fromDraft(
      idempotencyKey: createUuidV4(),
      displayName: '테스터',
      draft: draft,
    );
    expect(request.birthDate, DateTime(2000, 2, 29));
    expect(request.birthYear, 2000);
  });
  test('gender is required and travels with the privacy agreement', () {
    final draft = AccountCompletionDraft(
      birthYear: 1990,
      birthMonth: 3,
      birthDay: 21,
      adultAgeConfirmed: true,
      termsAccepted: true,
      privacyAccepted: true,
    );
    CompleteAccountRequest request(AccountCompletionDraft value) =>
        CompleteAccountRequest.fromDraft(
          idempotencyKey: createUuidV4(),
          displayName: '테스터',
          draft: value,
        );
    expect(draft.canComplete, isFalse);
    final withGender = draft.copyWith(gender: ProfileGender.female);
    expect(withGender.canComplete, isTrue);
    expect(request(withGender).gender, ProfileGender.female);
    expect(request(withGender).genderConsentAccepted, isTrue);
    expect(withGender.copyWith(privacyAccepted: false).canComplete, isFalse);
  });

  test(
    'account completion requires an eligible year and required agreements',
    () {
      final incomplete = AccountCompletionDraft(
        birthYear: AccountCompletionDraft.latestEligibleBirthYear(),
        birthMonth: 1,
        birthDay: 1,
        gender: ProfileGender.other,
        adultAgeConfirmed: true,
        termsAccepted: true,
      );
      final complete = incomplete.copyWith(privacyAccepted: true);

      expect(incomplete.canComplete, isFalse);
      expect(complete.canComplete, isTrue);
      expect(complete.marketingOptIn, isFalse);
    },
  );

  test('account completion request carries a fresh v4 key', () {
    final request = CompleteAccountRequest.fromDraft(
      idempotencyKey: createUuidV4(),
      displayName: '새사용자',
      draft: AccountCompletionDraft(
        birthYear: AccountCompletionDraft.latestEligibleBirthYear(),
        birthMonth: 1,
        birthDay: 1,
        gender: ProfileGender.male,
        adultAgeConfirmed: true,
        termsAccepted: true,
        privacyAccepted: true,
      ),
    );
    expect(
      request.idempotencyKey,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
  });

  testWidgets(
    'signup confirmation enables completion only after required input',
    (tester) async {
      var completions = 0;
      final draft = await pumpAccountSetup(
        tester,
        const AccountCompletionDraft(),
        onComplete: () => completions += 1,
      );
      final next = find.byKey(
        const ValueKey<String>('profile-setup-next-button'),
      );
      final start = find.byKey(
        const ValueKey<String>('complete-signup-button'),
      );

      // The agreements are not asked before the birth date and gender.
      expect(tester.widget<OnboardingPrimaryButton>(next).onPressed, isNull);

      await typeEligibleBirthDate(tester);
      await pickGender(tester);
      expect(start, findsNothing);
      await showNextSetupStep(tester);
      expect(tester.widget<AppButton>(start).onPressed, isNull);
      await checkSetupAgreements(tester);

      expect(tester.widget<AppButton>(start).onPressed, isNotNull);
      expect(draft().marketingOptIn, isFalse);

      await tester.tap(start);
      expect(completions, 1);
    },
  );

  testWidgets('all agreement includes the optional marketing choice', (
    tester,
  ) async {
    final draft = await pumpAccountSetup(
      tester,
      AccountCompletionDraft(
        birthYear: AccountCompletionDraft.latestEligibleBirthYear(),
        birthMonth: 1,
        birthDay: 1,
        gender: ProfileGender.male,
      ),
    );
    await showNextSetupStep(tester);
    expect(find.text('[선택] 광고성 정보 알림 받기'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('all-agreements-row')));
    await tester.pumpAndSettle();

    expect(draft().hasRequiredAgreements, isTrue);
    expect(draft().marketingOptIn, isTrue);
    expect(draft().canComplete, isTrue);
  });

  testWidgets('약관 전체 동의 is checked only while all four are, and a '
      'tap then clears all four', (tester) async {
    final draft = await pumpAccountSetup(
      tester,
      AccountCompletionDraft(
        birthYear: AccountCompletionDraft.latestEligibleBirthYear(),
        birthMonth: 1,
        birthDay: 1,
        gender: ProfileGender.male,
      ),
    );
    final all = find.byKey(const ValueKey<String>('all-agreements-row'));
    bool checked() => tester
        .widget<Checkbox>(
          find.descendant(of: all, matching: find.byType(Checkbox)),
        )
        .value!;
    await showNextSetupStep(tester);

    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(checked(), isTrue);

    // Only the 선택 one let go: the required three stay, 전체 does not.
    await tester.tap(
      find.byKey(const ValueKey<String>('marketing-agreement-row')),
    );
    await tester.pumpAndSettle();
    expect(draft().hasRequiredAgreements, isTrue);
    expect(checked(), isFalse);

    // A tap now checks all four again.
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(draft().marketingOptIn, isTrue);
    expect(checked(), isTrue);

    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(draft().hasRequiredAgreements, isFalse);
    expect(draft().marketingOptIn, isFalse);
  });

  testWidgets('a screen reader names each check box by its row, and each '
      'document by what it opens', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpAccountSetup(
      tester,
      AccountCompletionDraft(
        birthYear: AccountCompletionDraft.latestEligibleBirthYear(),
        birthMonth: 1,
        birthDay: 1,
        gender: ProfileGender.male,
      ),
    );
    await showNextSetupStep(tester);

    final terms = find.byKey(const ValueKey<String>('terms-agreement-row'));
    expect(
      tester.getSemantics(
        find.descendant(of: terms, matching: find.byType(Checkbox)),
      ),
      matchesSemantics(
        label: '[필수] 서비스 이용약관 동의',
        hasCheckedState: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    expect(find.byTooltip('서비스 이용약관 보기'), findsOneWidget);
    expect(find.byTooltip('개인정보 처리방침 보기'), findsOneWidget);
    expect(find.byTooltip('약관 전문 보기'), findsNothing);
    expect(find.bySemanticsLabel('[필수] 서비스 이용약관 동의'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('closing the agreements sheet leaves the page as it was, and '
      'the checks are there when it opens again', (tester) async {
    await pumpAccountSetup(
      tester,
      AccountCompletionDraft(
        birthYear: AccountCompletionDraft.latestEligibleBirthYear(),
        birthMonth: 1,
        birthDay: 1,
        gender: ProfileGender.male,
      ),
    );
    final all = find.byKey(const ValueKey<String>('all-agreements-row'));
    bool checked() => tester
        .widget<Checkbox>(
          find.descendant(of: all, matching: find.byType(Checkbox)),
        )
        .value!;

    await showNextSetupStep(tester);
    expect(checked(), isFalse);
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(checked(), isTrue);

    // A tap above the sheet closes it.
    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();
    expect(all, findsNothing);
    expect(find.text('관심 주종'), findsOneWidget);
    expect(find.text('다음'), findsOneWidget);

    await showNextSetupStep(tester);
    expect(checked(), isTrue);
  });

  testWidgets('while the save runs the sheet is busy; a save that fails '
      'leaves it open, says so, and takes another press', (tester) async {
    var submitting = false;
    var completions = 0;
    late StateSetter setHost;
    var account = AccountCompletionDraft(
      birthYear: AccountCompletionDraft.latestEligibleBirthYear(),
      birthMonth: 1,
      birthDay: 1,
      gender: ProfileGender.male,
    );
    await pumpTestScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          setHost = setState;
          return ProfileSetupScreen(
            profileDraft: _validProfile,
            onProfileChanged: (_) {},
            accountDraft: account,
            onAccountChanged: (updated) => setState(() => account = updated),
            onComplete: () => setState(() {
              completions += 1;
              submitting = true;
            }),
            onOpenTerms: () {},
            onOpenPrivacy: () {},
            submitting: submitting,
          );
        },
      ),
    );
    final start = find.byKey(const ValueKey<String>('complete-signup-button'));
    await showNextSetupStep(tester);
    await checkSetupAgreements(tester);
    await startFromSetupAgreements(tester);

    // Busy: neither the button nor a row takes another press.
    expect(find.text('가입하는 중...'), findsWidgets);
    expect(tester.widget<AppButton>(start).onPressed, isNull);
    await tester.tap(start, warnIfMissed: false);
    await tester.tap(
      find.byKey(const ValueKey<String>('adult-agreement-row')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(completions, 1);
    expect(account.adultAgeConfirmed, isTrue);

    // The save did not go through: the page is still here.
    final failure = find.byKey(const ValueKey<String>('app-notice-on-top'));
    expect(failure, findsNothing);
    setHost(() => submitting = false);
    await tester.pumpAndSettle();
    expect(failure, findsOneWidget);
    // At the bottom, resting on the sheet: it covers none of the sheet.
    expect(
      tester.getRect(failure).bottom,
      lessThanOrEqualTo(tester.getRect(find.text('약관에 동의해 주세요')).top),
    );
    expect(find.text('술결 시작하기'), findsOneWidget);
    expect(tester.widget<AppButton>(start).onPressed, isNotNull);

    await startFromSetupAgreements(tester);
    expect(completions, 2);
    expect(failure, findsNothing);
  });

  testWidgets('a name taken meanwhile: the sheet closes and the name field '
      'says 다른 분이 먼저 쓰고 있어요, with 다음 off until the name changes', (
    tester,
  ) async {
    var submitting = false;
    Object? saveError;
    late StateSetter setHost;
    var profile = _validProfile;
    var account = AccountCompletionDraft(
      birthYear: AccountCompletionDraft.latestEligibleBirthYear(),
      birthMonth: 1,
      birthDay: 1,
      gender: ProfileGender.male,
    );
    await pumpTestScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          setHost = setState;
          return ProfileSetupScreen(
            profileDraft: profile,
            onProfileChanged: (updated) => setState(() => profile = updated),
            accountDraft: account,
            onAccountChanged: (updated) => setState(() => account = updated),
            onComplete: () => setState(() => submitting = true),
            onOpenTerms: () {},
            onOpenPrivacy: () {},
            submitting: submitting,
            saveError: saveError,
          );
        },
      ),
    );
    final feedback = find.byKey(
      const ValueKey<String>('profile-setup-nickname-feedback'),
    );
    await showNextSetupStep(tester);
    await checkSetupAgreements(tester);
    await startFromSetupAgreements(tester);
    expect(feedback, findsNothing);

    setHost(() {
      submitting = false;
      saveError = const AccountCompletionException(
        AccountCompletionOperation.complete,
        code: 'display_name_taken',
      );
    });
    await tester.pumpAndSettle();
    expect(find.text('술결 시작하기'), findsNothing);
    expect(find.text(nicknameTakenNotice), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('app-notice-on-top')),
      findsNothing,
    );
    expect(feedback, findsOneWidget);
    expect(
      tester
          .widget<OnboardingPrimaryButton>(
            find.byKey(const ValueKey<String>('profile-setup-next-button')),
          )
          .onPressed,
      isNull,
    );

    // Another name takes the message away and 다음 comes back.
    await tester.enterText(
      find.byKey(const ValueKey<String>('profile-setup-nickname-field')),
      '새민지',
    );
    await tester.pumpAndSettle();
    expect(feedback, findsNothing);
    expect(
      tester
          .widget<OnboardingPrimaryButton>(
            find.byKey(const ValueKey<String>('profile-setup-next-button')),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('a name typed is checked once the typing stops, only when the '
      'field\'s rules let it through; a taken one is told at once', (
    tester,
  ) async {
    final asked = <String>[];
    var profile = ProfileSetupDraft(displayName: '');
    await pumpTestScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) => ProfileSetupScreen(
          profileDraft: profile,
          onProfileChanged: (updated) => setState(() => profile = updated),
          accountDraft: const AccountCompletionDraft(),
          onAccountChanged: (_) {},
          onComplete: () {},
          onOpenTerms: () {},
          onOpenPrivacy: () {},
          onCheckNickname: (name) async {
            asked.add(name);
            return name != '민지';
          },
        ),
      ),
    );
    final field = find.byKey(
      const ValueKey<String>('profile-setup-nickname-field'),
    );
    // One letter is not asked about; neither is a name still being typed.
    await tester.enterText(field, '민');
    await tester.pump(const Duration(seconds: 1));
    expect(asked, isEmpty);
    await tester.enterText(field, '민');
    await tester.enterText(field, '민지');
    await tester.pump(const Duration(milliseconds: 200));
    expect(asked, isEmpty);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(asked, <String>['민지']);
    expect(find.text(nicknameTakenNotice), findsOneWidget);

    await tester.enterText(field, '하린');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(asked, <String>['민지', '하린']);
    expect(find.text(nicknameTakenNotice), findsNothing);
  });

  group('one question at a time', () {
    /// A fresh page whose drafts the test host keeps.
    Future<void> pumpFresh(WidgetTester tester) async {
      var profile = ProfileSetupDraft(displayName: '');
      var account = const AccountCompletionDraft();
      await pumpTestScreen(
        tester,
        StatefulBuilder(
          builder: (context, setState) => ProfileSetupScreen(
            profileDraft: profile,
            onProfileChanged: (updated) => setState(() => profile = updated),
            accountDraft: account,
            onAccountChanged: (updated) => setState(() => account = updated),
            onComplete: () {},
            onOpenTerms: () {},
            onOpenPrivacy: () {},
          ),
        ),
      );
    }

    final nickname = find.byKey(
      const ValueKey<String>('profile-setup-nickname-field'),
    );
    final birthDate = find.byKey(const ValueKey<String>('birth-date-field'));
    final agreements = find.byKey(const ValueKey<String>('all-agreements-row'));

    testWidgets('the one being asked is on top, the answered ones under it, '
        'the newest first, and the agreements come in a sheet', (tester) async {
      await pumpFresh(tester);
      double top(Finder finder) => tester.getTopLeft(finder).dy;

      // Only the nickname at first, with the keyboard already on it, and
      // no question over it.
      expect(find.text('닉네임'), findsOneWidget);
      expect(find.text('닉네임을 알려 주세요'), findsNothing);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(birthDate, findsNothing);
      expect(find.text('와인'), findsNothing);

      // The keyboard's done key moves on as 다음 does.
      await tester.enterText(nickname, '민지');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await typeEligibleBirthDate(tester);
      expect(find.text('기본 정보'), findsOneWidget);
      expect(top(birthDate), lessThan(top(nickname)));
      expect(find.text('와인'), findsNothing);

      // Both pickers answered bring the interests without a press.
      await pickGender(tester);
      expect(find.text('관심 주종'), findsOneWidget);
      expect(top(find.text('와인')), lessThan(top(birthDate)));
      expect(top(birthDate), lessThan(top(nickname)));
      expect(agreements, findsNothing);

      await tester.tap(find.text('와인'));
      await tester.pump();
      await showNextSetupStep(tester);
      expect(find.text('약관에 동의해 주세요'), findsOneWidget);
      expect(agreements, findsOneWidget);
      expect(find.text('술결 시작하기'), findsOneWidget);
      // The page under the sheet still shows its last step.
      expect(find.text('관심 주종'), findsOneWidget);
    });

    testWidgets('the birth date is typed: the keyboard comes up on it when '
        'its step appears, and six digits read as a date', (tester) async {
      var account = const AccountCompletionDraft();
      var profile = ProfileSetupDraft(displayName: '');
      await pumpTestScreen(
        tester,
        StatefulBuilder(
          builder: (context, setState) => ProfileSetupScreen(
            profileDraft: profile,
            onProfileChanged: (updated) => setState(() => profile = updated),
            accountDraft: account,
            onAccountChanged: (updated) => setState(() => account = updated),
            onComplete: () {},
            onOpenTerms: () {},
            onOpenPrivacy: () {},
          ),
        ),
      );
      await tester.enterText(nickname, '민지');
      await tester.pump();
      await showNextSetupStep(tester);
      final field = find.descendant(
        of: birthDate,
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
      expect(
        tester.widget<EditableText>(field).keyboardType,
        TextInputType.number,
      );
      String shown() => tester.widget<EditableText>(field).controller.text;
      const feedback = ValueKey<String>('birth-date-feedback');

      // Dots come in as the digits do; what is not a digit stays out.
      await tester.enterText(field, '9710');
      await tester.pump();
      expect(shown(), '97.10');
      expect(account.birthDate, isNull);
      await tester.enterText(field, '97-10-02x');
      await tester.pump();
      expect(shown(), '97.10.02');
      expect(account.birthDate, DateTime(1997, 10, 2));
      expect(find.byKey(feedback), findsNothing);

      // A digit that leaves no month or day to come is not let in, and
      // nothing is said under the field.
      await tester.enterText(field, '97');
      await tester.pump();
      for (final refused in ['973', '9713', '9700']) {
        await tester.enterText(field, refused);
        await tester.pump();
        expect(shown(), '97', reason: refused);
      }
      await tester.enterText(field, '9702');
      await tester.pump();
      for (final refused in ['97024', '970230', '970229']) {
        await tester.enterText(field, refused);
        await tester.pump();
        expect(shown(), '97.02', reason: refused);
      }
      expect(account.birthDate, isNull);
      expect(find.byKey(feedback), findsNothing);
      // 29 February in a leap year is a day.
      await tester.enterText(field, '960229');
      await tester.pump();
      expect(account.birthDate, DateTime(1996, 2, 29));

      // A year up to this one is of this century: under nineteen here.
      await tester.enterText(field, '200101');
      await tester.pump();
      expect(account.birthYear, 2020);
      expect(find.text('만 19세 이상만 가입할 수 있어요.'), findsOneWidget);
    });

    testWidgets('a page opened with a draft starts where the draft stops', (
      tester,
    ) async {
      // Interests chosen, the nickname still missing: the nickname is asked.
      await pumpTestScreen(
        tester,
        ProfileSetupScreen(
          profileDraft: ProfileSetupDraft(
            displayName: '',
            interestedDrinkTypes: const {DrinkType.wine},
          ),
          onProfileChanged: (_) {},
          accountDraft: const AccountCompletionDraft(),
          onAccountChanged: (_) {},
          onComplete: () {},
          onOpenTerms: () {},
          onOpenPrivacy: () {},
        ),
      );
      expect(find.text('닉네임'), findsOneWidget);
      expect(birthDate, findsNothing);

      // A birth date given before: its step is asked, with the date in the
      // field.
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpTestScreen(
        tester,
        ProfileSetupScreen(
          profileDraft: ProfileSetupDraft(displayName: '민지'),
          onProfileChanged: (_) {},
          accountDraft: AccountCompletionDraft(
            birthYear: AccountCompletionDraft.latestEligibleBirthYear(),
            birthMonth: 1,
            birthDay: 1,
          ),
          onAccountChanged: (_) {},
          onComplete: () {},
          onOpenTerms: () {},
          onOpenPrivacy: () {},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('기본 정보'), findsOneWidget);
      final yy = '${AccountCompletionDraft.latestEligibleBirthYear() % 100}'
          .padLeft(2, '0');
      expect(find.text('$yy.01.01'), findsOneWidget);
      expect(find.text('와인'), findsNothing);
    });
  });

  group('profile draft fields', () {
    Widget setupScreen({
      required ProfileSetupDraft draft,
      required ValueChanged<ProfileSetupDraft> onChanged,
      AccountCompletionDraft account = const AccountCompletionDraft(),
      VoidCallback? onComplete,
    }) => ProfileSetupScreen(
      profileDraft: draft,
      onProfileChanged: onChanged,
      accountDraft: account,
      onAccountChanged: (_) {},
      onComplete: onComplete ?? () {},
      onOpenTerms: () {},
      onOpenPrivacy: () {},
    );

    Future<ProfileSetupDraft Function()> pumpSetup(
      WidgetTester tester, {
      String displayName = '',
      AccountCompletionDraft account = const AccountCompletionDraft(),
      VoidCallback? onComplete,
    }) async {
      var draft = ProfileSetupDraft(displayName: displayName);
      await pumpTestScreen(
        tester,
        StatefulBuilder(
          builder: (context, setState) => setupScreen(
            draft: draft,
            onChanged: (updatedDraft) => setState(() => draft = updatedDraft),
            account: account,
            onComplete: onComplete,
          ),
        ),
      );
      return () => draft;
    }

    testWidgets('the name field updates the draft', (tester) async {
      final draft = await pumpSetup(tester);

      await tester.enterText(
        find.byKey(const ValueKey<String>('profile-setup-nickname-field')),
        '민지',
      );
      await tester.pump();

      expect(draft().displayName, '민지');
    });

    testWidgets('a space or a mark does not go into the name; a name too '
        'short turns 다음 off and writes nothing under the field', (
      tester,
    ) async {
      final draft = await pumpSetup(tester);
      final next = find.byKey(
        const ValueKey<String>('profile-setup-next-button'),
      );
      Future<void> type(String name) async {
        await tester.enterText(
          find.byKey(const ValueKey<String>('profile-setup-nickname-field')),
          name,
        );
        await tester.pump();
      }

      bool canGoOn() =>
          tester.widget<OnboardingPrimaryButton>(next).onPressed != null;

      // A name too short turns 다음 off; the notice over 다음 is its own
      // test, nothing is written under the field.
      await type('민');
      expect(find.text('2자 이상으로 입력해 주세요.'), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('profile-setup-nickname-feedback')),
        findsNothing,
      );
      expect(canGoOn(), isFalse);

      await type('민지!');
      expect(draft().displayName, '민지');
      expect(find.text('한글, 영문, 숫자만 사용할 수 있어요.'), findsNothing);
      // As in My Page's popup, no count of the letters.
      expect(find.textContaining('/12'), findsNothing);
      expect(canGoOn(), isTrue);

      await type('민 지 2');
      expect(draft().displayName, '민지2');
      expect(find.text('띄어쓰기 없이 입력해 주세요.'), findsNothing);
      expect(canGoOn(), isTrue);

      await type('민지');
      expect(
        find.byKey(const ValueKey<String>('profile-setup-nickname-feedback')),
        findsNothing,
      );
      expect(canGoOn(), isTrue);
    });

    testWidgets('the 천지인 keyboard\'s marks on the way to a vowel are kept, '
        'so the syllable can form', (tester) async {
      final draft = await pumpSetup(tester);

      // ㅅ, then ㆍ and ㅣ make 서.
      for (final typed in <String>[
        'ㅅㆍ',
        'ㅇᆢ',
        'ㅅ\u119E',
        'ㅅ\u00B7',
        'ㅇ\u2025',
      ]) {
        await tester.enterText(
          find.byKey(const ValueKey<String>('profile-setup-nickname-field')),
          typed,
        );
        await tester.pump();
        expect(draft().displayName, typed);
        // Still being typed: nothing is said about it.
        expect(
          find.byKey(const ValueKey<String>('profile-setup-nickname-feedback')),
          findsNothing,
        );
      }

      // 완료 on the keyboard over a name a dot was left in says why, and
      // the next key takes the line away.
      await tester.enterText(
        find.byKey(const ValueKey<String>('profile-setup-nickname-field')),
        '서ㆍ연',
      );
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(find.text('한글, 영문, 숫자만 사용할 수 있어요.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey<String>('profile-setup-nickname-field')),
        '서연',
      );
      await tester.pump();
      expect(draft().displayName, '서연');
      expect(
        find.byKey(const ValueKey<String>('profile-setup-nickname-feedback')),
        findsNothing,
      );
    });

    testWidgets('다음 over a name with a consonant or vowel standing alone '
        'says so in a notice and asks nothing further', (tester) async {
      final draft = await pumpSetup(tester);
      final nameField = find.byKey(
        const ValueKey<String>('profile-setup-nickname-field'),
      );
      final next = find.byKey(
        const ValueKey<String>('profile-setup-next-button'),
      );
      final notice = find.descendant(
        of: find.byType(SnackBar),
        matching: find.textContaining('한글은 완성된 글자로 입력해 주세요.'),
      );

      await tester.enterText(nameField, 'ㅋㅋ');
      await tester.pump();
      expect(draft().displayName, 'ㅋㅋ');
      // 다음 is on, so the press can say why.
      expect(tester.widget<OnboardingPrimaryButton>(next).onPressed, isNotNull);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(notice, findsOneWidget);
      expect(find.text('기본 정보'), findsNothing);
      // The notice rests over 다음, and nothing is written under the field.
      expect(
        tester.getRect(notice).bottom,
        lessThanOrEqualTo(tester.getRect(next).top),
      );
      expect(
        find.byKey(const ValueKey<String>('profile-setup-nickname-feedback')),
        findsNothing,
      );

      // 완료 on the keyboard is 다음 too.
      await tester.enterText(nameField, '민ㅈ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('기본 정보'), findsNothing);

      await tester.enterText(nameField, '민지');
      await tester.pump();
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('기본 정보'), findsOneWidget);
    });

    testWidgets('a one-letter name is told it takes two: when 다음 is '
        'pressed while off, and when it sits a moment', (tester) async {
      final draft = await pumpSetup(tester);
      final nameField = find.byKey(
        const ValueKey<String>('profile-setup-nickname-field'),
      );
      final next = find.byKey(
        const ValueKey<String>('profile-setup-next-button'),
      );
      final notice = find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('닉네임은 2글자 이상 입력해 주세요.'),
      );

      await tester.enterText(nameField, '민');
      await tester.pump();
      expect(draft().displayName, '민');
      expect(tester.widget<OnboardingPrimaryButton>(next).onPressed, isNull);
      // Typed a moment ago: nothing yet.
      await tester.pump(const Duration(milliseconds: 1000));
      expect(notice, findsNothing);
      // Left there: the notice comes, over 다음.
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 300));
      expect(notice, findsOneWidget);
      expect(
        tester.getRect(notice).bottom,
        lessThanOrEqualTo(tester.getRect(next).top),
      );
      ScaffoldMessenger.of(tester.element(nameField)).clearSnackBars();
      await tester.pumpAndSettle();

      // Pressed while off: told at once, and nothing further is asked.
      await tester.tap(next);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(notice, findsOneWidget);
      expect(find.text('기본 정보'), findsNothing);
      ScaffoldMessenger.of(tester.element(nameField)).clearSnackBars();
      await tester.pumpAndSettle();

      // A second letter before the moment is up: nothing is said.
      await tester.enterText(nameField, '');
      await tester.enterText(nameField, '민');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.enterText(nameField, '민지');
      await tester.pump(const Duration(seconds: 2));
      expect(notice, findsNothing);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('기본 정보'), findsOneWidget);
    });

    testWidgets('drink-interest tiles update the draft', (tester) async {
      // A page that already has the birth date and gender shows the tiles.
      final draft = await pumpSetup(
        tester,
        displayName: '민지',
        account: AccountCompletionDraft(
          birthYear: AccountCompletionDraft.latestEligibleBirthYear(),
          birthMonth: 1,
          birthDay: 1,
          gender: ProfileGender.female,
        ),
      );
      await showNextSetupStep(tester);

      await tester.tap(find.text('와인'));
      await tester.pump();

      expect(draft().interestedDrinkTypes, contains(DrinkType.wine));
      expect(find.byType(OnboardingDrinkTile), findsNWidgets(4));
      expect(find.text('사케'), findsOneWidget);
      for (final absent in ['쇼추', '리큐르', '중국술', '맥주', '칵테일']) {
        expect(find.text(absent), findsNothing);
      }
    });
  });
}
