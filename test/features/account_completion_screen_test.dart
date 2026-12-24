import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:flutter/material.dart';
import 'package:soolgyul/src/core/ids.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/onboarding/presentation/auth/profile_setup_screen.dart';
import 'package:soolgyul/src/features/onboarding/presentation/widgets/onboarding_buttons.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_draft.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_gateway.dart';
import 'package:soolgyul/src/features/profile/data/nickname_check.dart';
import 'package:soolgyul/src/features/profile/data/profile_setup_draft.dart';
import 'package:soolgyul/src/widgets/app_button.dart';
import 'package:soolgyul/src/widgets/app_selection_mark.dart';

import '../support/app_test_harness.dart';

final _validProfile = ProfileSetupDraft(
  displayName: '민지',
  interestedDrinkTypes: const {DrinkType.wine},
);

/// Pumps the setup screen with a valid profile around [initial] and returns
/// the account draft as the screen last reported it.
/// It opens on [at], with the name given.
Future<AccountCompletionDraft Function()> pumpAccountSetup(
  WidgetTester tester,
  AccountCompletionDraft initial, {
  ProfileSetupStep at = ProfileSetupStep.gender,
  VoidCallback? onComplete,
}) async {
  step.value = at;
  var draft = initial;
  await pumpTestScreen(
    tester,
    StatefulBuilder(
      builder: (context, setState) => ProfileSetupScreen(
        step: step,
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

/// The page shown, as the header shares it; each test starts on the name.
final step = ValueNotifier(ProfileSetupStep.name);

void main() {
  setUp(() => step.value = ProfileSetupStep.name);

  test('birth date validates leap days and sends date without timezone', () {
    final draft = const AccountCompletionDraft(
      birthYear: 2000,
      birthMonth: 2,
      birthDay: 29,
      gender: ProfileGender.other,
      adultAgeConfirmed: true,
      termsAccepted: true,
      privacyAccepted: true,
    );
    expect(draft.canComplete, isTrue);
    expect(draft.copyWith(birthYear: 2001).canComplete, isFalse);
    expect(draft.copyWith(birthMonth: 4, birthDay: 31).canComplete, isFalse);
    expect(draft.copyWith(clearBirthDate: true).canComplete, isFalse);
    expect(draft.gender, ProfileGender.other);
    final request = CompleteAccountRequest.fromDraft(
      idempotencyKey: createUuidV4(),
      displayName: '테스터',
      draft: draft,
    );
    expect(request.birthDate, DateTime(2000, 2, 29));
    expect(request.birthYear, 2000);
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
        gender: ProfileGender.other,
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
        at: ProfileSetupStep.birthday,
        onComplete: () => completions += 1,
      );
      final next = find.byKey(
        const ValueKey<String>('profile-setup-next-button'),
      );
      final start = find.byKey(
        const ValueKey<String>('complete-signup-button'),
      );

      // The agreements are not asked before the birthday and the gender.
      bool nextOn() =>
          tester.widget<OnboardingPrimaryButton>(next).onPressed != null;
      expect(nextOn(), isFalse);

      await turnEligibleBirthday(tester);
      expect(nextOn(), isTrue);
      await showNextSetupStep(tester);
      expect(nextOn(), isFalse);
      await chooseGender(tester);
      expect(nextOn(), isTrue);
      expect(draft().gender, ProfileGender.female);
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
        gender: ProfileGender.other,
      ),
    );
    await showNextSetupStep(tester);
    expect(find.text('선택'), findsOneWidget);
    expect(find.text('광고성 정보 알림 받기'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('all-agreements-row')));
    await tester.pumpAndSettle();

    expect(draft().hasRequiredAgreements, isTrue);
    expect(draft().marketingOptIn, isTrue);
    expect(draft().canComplete, isTrue);
  });

  testWidgets('모두 동의할게요 is checked only while all four are, and a '
      'tap then clears all four', (tester) async {
    final draft = await pumpAccountSetup(
      tester,
      AccountCompletionDraft(
        birthYear: AccountCompletionDraft.latestEligibleBirthYear(),
        birthMonth: 1,
        birthDay: 1,
        gender: ProfileGender.other,
      ),
    );
    final all = find.byKey(const ValueKey<String>('all-agreements-row'));
    bool checked() => tester
        .widget<AppSelectionMark>(
          find.descendant(of: all, matching: find.byType(AppSelectionMark)),
        )
        .selected;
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
        gender: ProfileGender.other,
      ),
    );
    await showNextSetupStep(tester);

    final terms = find.byKey(const ValueKey<String>('terms-agreement-row'));
    expect(
      tester.getSemantics(
        find.descendant(
          of: terms,
          matching: find.bySemanticsLabel('필수 서비스 이용약관'),
        ),
      ),
      isSemantics(
        hasCheckedState: true,
        isChecked: false,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    expect(find.byTooltip('서비스 이용약관 보기'), findsOneWidget);
    expect(find.byTooltip('개인정보 처리방침 보기'), findsOneWidget);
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
        gender: ProfileGender.other,
      ),
    );
    final all = find.byKey(const ValueKey<String>('all-agreements-row'));
    bool checked() => tester
        .widget<AppSelectionMark>(
          find.descendant(of: all, matching: find.byType(AppSelectionMark)),
        )
        .selected;

    await showNextSetupStep(tester);
    expect(checked(), isFalse);
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(checked(), isTrue);

    // A tap above the sheet closes it.
    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();
    expect(all, findsNothing);
    expect(find.text('추천을 위해\n성별을 알려 주세요'), findsOneWidget);
    expect(find.text('다음'), findsOneWidget);

    await showNextSetupStep(tester);
    expect(checked(), isTrue);
  });

  testWidgets('while the save runs the sheet is busy; a save that fails '
      'leaves it open, says so, and takes another press', (tester) async {
    step.value = ProfileSetupStep.gender;
    var submitting = false;
    var completions = 0;
    late StateSetter setHost;
    var account = AccountCompletionDraft(
      birthYear: AccountCompletionDraft.latestEligibleBirthYear(),
      birthMonth: 1,
      birthDay: 1,
      gender: ProfileGender.other,
    );
    await pumpTestScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          setHost = setState;
          return ProfileSetupScreen(
            step: step,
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
      lessThanOrEqualTo(
        tester
            .getRect(find.byKey(const ValueKey<String>('all-agreements-row')))
            .top,
      ),
    );
    expect(find.text('동의하고 시작하기'), findsOneWidget);
    expect(tester.widget<AppButton>(start).onPressed, isNotNull);

    await startFromSetupAgreements(tester);
    expect(completions, 2);
    expect(failure, findsNothing);
  });

  testWidgets('a name taken meanwhile: the sheet closes and the name field '
      'says 다른 분이 먼저 쓰고 있어요, with 다음 off until the name changes', (
    tester,
  ) async {
    step.value = ProfileSetupStep.gender;
    var submitting = false;
    Object? saveError;
    late StateSetter setHost;
    var profile = _validProfile;
    var account = AccountCompletionDraft(
      birthYear: AccountCompletionDraft.latestEligibleBirthYear(),
      birthMonth: 1,
      birthDay: 1,
      gender: ProfileGender.other,
    );
    await pumpTestScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          setHost = setState;
          return ProfileSetupScreen(
            step: step,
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
    expect(find.text('동의하고 시작하기'), findsNothing);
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
          step: step,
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
            step: step,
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
    final agreements = find.byKey(const ValueKey<String>('all-agreements-row'));

    testWidgets(
      'the name, the birthday and the gender, each alone on its page, '
      'and the agreements come in a sheet',
      (tester) async {
        await pumpFresh(tester);

        // The keyboard is already on the name.
        expect(find.text('어떤 이름으로\n불러 드릴까요?'), findsOneWidget);
        expect(tester.testTextInput.isVisible, isTrue);

        // The keyboard's done key moves on as 다음 does.
        await tester.enterText(nickname, '민지');
        await tester.pump();
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(step.value, ProfileSetupStep.birthday);
        expect(nickname, findsNothing);
        expect(find.text('생일을 알려 주세요'), findsOneWidget);
        // The 관심 주종 are not asked.
        expect(find.text('관심 주종'), findsNothing);

        // The gender after it, with what it is for.
        await turnEligibleBirthday(tester);
        await showNextSetupStep(tester);
        expect(step.value, ProfileSetupStep.gender);
        expect(find.text('추천을 위해\n성별을 알려 주세요'), findsOneWidget);
        expect(find.text('성별에 따라 추천하는 술이 달라져요'), findsOneWidget);
        for (final word in <String>['여성', '남성', '선택 안 함']) {
          expect(find.text(word), findsOneWidget);
        }
        await chooseGender(tester);
        expect(agreements, findsNothing);
        await showNextSetupStep(tester);
        expect(agreements, findsOneWidget);

        // The header's back gives the name again, as it was typed.
        await tester.tapAt(const Offset(200, 40));
        await tester.pumpAndSettle();
        step.value = ProfileSetupStep.name;
        await tester.pumpAndSettle();
        expect(find.text('민지'), findsOneWidget);
      },
    );

    testWidgets('the wheels answer once turned, end with the year of the '
        'youngest member, and never leave a day its month has not', (
      tester,
    ) async {
      final draft = await pumpAccountSetup(
        tester,
        const AccountCompletionDraft(
          birthYear: 2001,
          birthMonth: 3,
          birthDay: 31,
        ),
        at: ProfileSetupStep.birthday,
      );
      await tester.drag(
        find.byKey(const ValueKey<String>('birth-month-wheel')),
        const Offset(0, 48),
      );
      await tester.pumpAndSettle();
      expect(draft().birthDate, DateTime(2001, 2, 28));

      await tester.fling(
        find.byKey(const ValueKey<String>('birth-year-wheel')),
        const Offset(0, -4000),
        8000,
      );
      await tester.pumpAndSettle();
      expect(
        draft().birthYear,
        AccountCompletionDraft.latestEligibleBirthYear(),
      );
      expect(draft().hasEligibleBirthYear, isTrue);
    });
  });

  group('profile draft fields', () {
    Widget setupScreen({
      required ProfileSetupDraft draft,
      required ValueChanged<ProfileSetupDraft> onChanged,
      AccountCompletionDraft account = const AccountCompletionDraft(),
      VoidCallback? onComplete,
    }) => ProfileSetupScreen(
      step: step,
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
      expect(find.text('생일을 알려 주세요'), findsNothing);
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
      expect(find.text('생일을 알려 주세요'), findsNothing);

      await tester.enterText(nameField, '민지');
      await tester.pump();
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('생일을 알려 주세요'), findsOneWidget);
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
      expect(find.text('생일을 알려 주세요'), findsNothing);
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
      expect(find.text('생일을 알려 주세요'), findsOneWidget);
    });
  });
}
