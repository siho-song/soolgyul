import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soolgyul/src/app/flows/app_gateways.dart';
import 'package:soolgyul/src/app/flows/flow_host.dart';
import 'package:soolgyul/src/app/flows/notification_prompt_coordinator.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/features/notifications/data/notification_access.dart';
import 'package:soolgyul/src/features/notifications/data/notification_prompt_memory.dart';
import 'package:soolgyul/src/features/notifications/presentation/notification_prompt_sheet.dart';
import 'package:soolgyul/src/features/notifications/presentation/widgets/notification_setting_row.dart';
import 'package:soolgyul/src/features/onboarding/data/sensory_questionnaire_data.dart';
import 'package:soolgyul/src/features/profile/data/marketing_consent_gateway.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';
import 'package:soolgyul/src/widgets/app_switch.dart';

class _Memory implements NotificationPromptMemory {
  NotificationPromptRecord? record = const NotificationPromptRecord();
  bool turnedOff = false;

  @override
  Future<NotificationPromptRecord?> read() async => record;

  @override
  Future<void> rememberAsked(DateTime at) async {
    record = NotificationPromptRecord(
      asks: (record?.asks ?? 0) + 1,
      lastAsked: at,
    );
  }

  @override
  Future<void> stopAsking() async => turnedOff = true;
}

class _Access extends PretendNotificationAccess {
  _Access({super.status});

  /// What the phone answers when it is asked.
  NotificationStatus? phoneAnswer;
  bool offline = false;
  int settingsOpened = 0;

  /// Holds [turnOn] while the phone's permission prompt is up.
  Completer<void>? prompt;

  @override
  Future<NotificationStatus> turnOn() async {
    await prompt?.future;
    if (offline) throw StateError('offline');
    return status = phoneAnswer ?? NotificationStatus.on;
  }

  @override
  Future<void> openPhoneSettings() async => settingsOpened++;
}

class _Consent implements MarketingConsentGateway {
  bool value = false;
  bool fail = false;
  bool failLoad = false;

  @override
  Future<bool> load() async {
    if (failLoad) throw StateError('offline');
    return value;
  }

  @override
  Future<bool> save(bool accepted) async {
    if (fail) throw StateError('offline');
    return value = accepted;
  }
}

class _Host implements FlowHost {
  _Host(this.router);

  @override
  final AppRouter router;
  final feedback = <String>[];

  @override
  bool get mounted => router.navigatorKey.currentContext != null;

  @override
  BuildContext get context => router.navigatorKey.currentContext!;

  @override
  void refresh(VoidCallback update) => update();

  @override
  void showFeedback(String message, {bool success = false}) =>
      feedback.add(message);

  @override
  void back() => router.pop();
}

void main() {
  final monday = DateTime(2026, 11, 9, 19);

  group('whether a member may be asked', () {
    bool ask({
      NotificationStatus status = NotificationStatus.off,
      int asks = 0,
      DateTime? lastAsked,
    }) => mayAskForNotifications(
      status: status,
      record: NotificationPromptRecord(asks: asks, lastAsked: lastAsked),
      now: monday,
    );

    test('asks a member whose notifications are off and never asked', () {
      expect(ask(), isTrue);
    });

    test('never asks when they are on or the phone refuses them', () {
      expect(ask(status: NotificationStatus.on), isFalse);
      expect(ask(status: NotificationStatus.blocked), isFalse);
    });

    test('waits a week after "not now", then asks once more only', () {
      final sixDaysAgo = monday.subtract(const Duration(days: 6));
      final sevenDaysAgo = monday.subtract(const Duration(days: 7));
      expect(ask(asks: 1, lastAsked: sixDaysAgo), isFalse);
      expect(ask(asks: 1, lastAsked: sevenDaysAgo), isTrue);
      expect(ask(asks: 2, lastAsked: sevenDaysAgo), isFalse);
    });
  });

  group('the moment to ask', () {
    bool moment(AppRoute? previous, AppRoute current, {bool card = false}) =>
        isNotificationPromptMoment(
          previous: previous,
          current: current,
          newRepeatCard: card,
        );

    test('back from a bottle\'s fit to the search', () {
      expect(moment(AppRoute.tasteFitDetail, AppRoute.tasteFitSearch), isTrue);
    });

    test('not when the fit page leads on to a record', () {
      expect(
        moment(AppRoute.tasteFitDetail, AppRoute.recordQuestions),
        isFalse,
      );
    });

    test('leaving a newly saved card that is not the first', () {
      expect(
        moment(AppRoute.onboardingResult, AppRoute.home, card: true),
        isTrue,
      );
      expect(moment(AppRoute.onboardingResult, AppRoute.home), isFalse);
    });

    test('not on any other change of page', () {
      expect(
        moment(AppRoute.home, AppRoute.tasteFitSearch, card: true),
        isFalse,
      );
      expect(moment(null, AppRoute.home), isFalse);
    });
  });

  group('what the phone remembers', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    test('counts the asks of each account apart', () async {
      String? account = 'a';
      final memory = DeviceNotificationPromptMemory(accountId: () => account);
      await memory.rememberAsked(monday);
      expect((await memory.read())!.asks, 1);
      expect((await memory.read())!.lastAsked, monday);

      account = 'b';
      expect((await memory.read())!.asks, 0);
      expect((await memory.read())!.lastAsked, isNull);
    });

    test('a member who turned them off by hand is not asked again', () async {
      final memory = DeviceNotificationPromptMemory(accountId: () => 'a');
      await memory.stopAsking();
      expect((await memory.read())!.asks, notificationPromptMaxAsks);
    });

    test('remembers nothing while nobody is signed in', () async {
      final memory = DeviceNotificationPromptMemory(accountId: () => null);
      await memory.rememberAsked(monday);
      expect(await memory.read(), isNull);
    });
  });

  group('asking', () {
    late AppRouter router;
    late _Host host;
    late _Memory memory;
    late _Access access;
    late _Consent consent;
    late NotificationPromptCoordinator coordinator;
    late Future<void> Function() pagesSettled;

    Future<void> pump(WidgetTester tester, {bool isWeb = false}) async {
      router = AppRouter(
        initialRoute: AppRoute.tasteFitSearch,
        child: const SizedBox(),
      );
      host = _Host(router);
      memory = _Memory();
      pagesSettled = () async {};
      access = _Access();
      consent = _Consent();
      coordinator = NotificationPromptCoordinator(
        host,
        AppGateways(
          sensoryQuestionnaireLoader: noSensoryQuestionnaire,
          isWeb: isWeb,
          marketingConsent: consent,
          notifications: access,
          notificationPromptMemory: memory,
        ),
        now: () => monday,
        pagesSettled: () => pagesSettled(),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          navigatorKey: router.navigatorKey,
          home: const Scaffold(),
        ),
      );
    }

    Future<bool> offer(WidgetTester tester) async {
      final done = coordinator.offer();
      await tester.pumpAndSettle();
      return done;
    }

    testWidgets('"알림 받기" turns them on and agrees to marketing', (
      tester,
    ) async {
      await pump(tester);
      final done = coordinator.offer();
      await tester.pumpAndSettle();
      expect(find.text('새 소식과 혜택을 알려 드릴까요?'), findsOneWidget);
      expect(find.text('알림을 받으면 광고성 정보(혜택·추천) 수신에 동의하게 돼요.'), findsOneWidget);

      await tester.tap(find.text('알림 받기'));
      await tester.pumpAndSettle();
      await done;

      expect(access.status, NotificationStatus.on);
      expect(consent.value, isTrue);
      expect(memory.record!.asks, 0);
      expect(host.feedback, <String>[
        '알림을 켰어요. 술결의 광고성 정보 수신 동의가 2026년 11월 9일 처리됐어요.',
      ]);
    });

    testWidgets('"다음에 할게요" changes nothing and counts as one ask', (
      tester,
    ) async {
      await pump(tester);
      final done = coordinator.offer();
      await tester.pumpAndSettle();
      await tester.tap(find.text('다음에 할게요'));
      await tester.pumpAndSettle();
      await done;

      expect(access.status, NotificationStatus.off);
      expect(consent.value, isFalse);
      expect(memory.record!.asks, 1);
      expect(memory.record!.lastAsked, monday);
    });

    testWidgets('a refusal on the phone leaves the marketing agreement off', (
      tester,
    ) async {
      await pump(tester);
      access.phoneAnswer = NotificationStatus.blocked;
      final done = coordinator.offer();
      await tester.pumpAndSettle();
      await tester.tap(find.text('알림 받기'));
      await tester.pumpAndSettle();
      await done;

      expect(consent.value, isFalse);
      expect(memory.record!.asks, 1);
      expect(host.feedback, isEmpty);
    });

    testWidgets('says so when they could not be turned on', (tester) async {
      await pump(tester);
      access.offline = true;
      final done = coordinator.offer();
      await tester.pumpAndSettle();
      await tester.tap(find.text('알림 받기'));
      await tester.pumpAndSettle();
      await done;

      expect(consent.value, isFalse);
      expect(memory.record!.asks, 0);
      // The switch is in 설정; my page itself has no such entry.
      expect(host.feedback.single, '알림을 켜지 못했어요. 잠시 후 내 정보의 설정에서 다시 켜 주세요.');
    });

    testWidgets('says so when the agreement could not be saved', (
      tester,
    ) async {
      await pump(tester);
      consent.fail = true;
      final done = coordinator.offer();
      await tester.pumpAndSettle();
      await tester.tap(find.text('알림 받기'));
      await tester.pumpAndSettle();
      await done;

      expect(access.status, NotificationStatus.on);
      expect(
        host.feedback.single,
        '알림은 켰지만 수신 동의를 저장하지 못했어요. 내 정보의 설정에서 다시 켜 주세요.',
      );
    });

    testWidgets('gives up on a page that never comes to rest, and asks at '
        'the next moment', (tester) async {
      await pump(tester);
      pagesSettled = () => Completer<void>().future;
      final stuck = coordinator.offer();
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      await stuck;
      expect(find.byType(NotificationPromptSheet), findsNothing);
      expect(memory.record!.asks, 0);

      pagesSettled = () async {};
      final done = coordinator.offer();
      await tester.pumpAndSettle();
      expect(find.byType(NotificationPromptSheet), findsOneWidget);
      await tester.tap(find.text('다음에 할게요'));
      await tester.pumpAndSettle();
      expect(await done, isTrue);
    });

    testWidgets('shows nothing to a member already asked twice', (
      tester,
    ) async {
      await pump(tester);
      memory.record = const NotificationPromptRecord(asks: 2);
      expect(await offer(tester), isFalse);
      expect(find.byType(NotificationPromptSheet), findsNothing);
    });

    testWidgets('shows nothing on the web or while signed out', (tester) async {
      await pump(tester, isWeb: true);
      await offer(tester);
      expect(find.byType(NotificationPromptSheet), findsNothing);

      await pump(tester);
      memory.record = null;
      await offer(tester);
      expect(find.byType(NotificationPromptSheet), findsNothing);
    });
  });

  group('the settings row', () {
    Future<void> pumpRow(
      WidgetTester tester,
      _Access? access, {
      _Consent? consent,
      _Memory? memory,
    }) => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: NotificationSettingRow(
            access: access,
            consent: consent ?? _Consent(),
            memory: memory,
            now: () => monday,
          ),
        ),
      ),
    );

    bool switchValue(WidgetTester tester) =>
        tester.widget<AppSwitch>(find.byType(AppSwitch)).value;

    testWidgets('one switch turns the phone and the agreement on and off '
        'together, and says so with the day', (tester) async {
      final access = _Access();
      final consent = _Consent();
      final memory = _Memory();
      await pumpRow(tester, access, consent: consent, memory: memory);
      await tester.pumpAndSettle();
      expect(find.text('새 소식과 혜택을 알려 드려요'), findsOneWidget);
      expect(find.byType(AppSwitch), findsOneWidget);
      expect(switchValue(tester), isFalse);

      await tester.tap(find.byType(AppSwitch));
      await tester.pumpAndSettle();
      expect(access.status, NotificationStatus.on);
      expect(consent.value, isTrue);
      expect(switchValue(tester), isTrue);
      expect(memory.turnedOff, isFalse);
      expect(
        find.text('알림을 켰어요. 술결의 광고성 정보 수신 동의가 2026년 11월 9일 처리됐어요.'),
        findsOneWidget,
      );

      await tester.tap(find.byType(AppSwitch));
      await tester.pumpAndSettle();
      expect(access.status, NotificationStatus.off);
      expect(consent.value, isFalse);
      expect(switchValue(tester), isFalse);
      expect(memory.turnedOff, isTrue);
      expect(
        find.text('알림을 껐어요. 술결의 광고성 정보 수신 동의 철회가 2026년 11월 9일 처리됐어요.'),
        findsOneWidget,
      );
    });

    testWidgets('shows the agreement, and offers to turn on a phone that '
        'does not show them yet', (tester) async {
      // Agreed at sign-up, but the phone never turned them on.
      final access = _Access();
      final consent = _Consent()..value = true;
      await pumpRow(tester, access, consent: consent);
      await tester.pumpAndSettle();
      expect(switchValue(tester), isTrue);
      expect(find.text('기기 알림이 꺼져 있어 알림이 오지 않아요.'), findsOneWidget);

      await tester.tap(find.text('알림 켜기'));
      await tester.pumpAndSettle();
      expect(access.status, NotificationStatus.on);
      expect(consent.value, isTrue);
      expect(switchValue(tester), isTrue);
      expect(find.text('알림 켜기'), findsNothing);
      expect(find.text('기기 알림이 꺼져 있어 알림이 오지 않아요.'), findsNothing);
      expect(find.text('알림을 켰어요.'), findsOneWidget);

      // On for the phone alone, from the time of two switches.
      await pumpRow(tester, _Access(status: NotificationStatus.on));
      await tester.pumpAndSettle();
      expect(switchValue(tester), isFalse);
      expect(find.text('알림 켜기'), findsNothing);
    });

    testWidgets('a member who agreed while the phone blocks them sees the '
        'switch on, and turning it off withdraws at once', (tester) async {
      final access = _Access(status: NotificationStatus.blocked);
      final consent = _Consent()..value = true;
      final memory = _Memory();
      await pumpRow(tester, access, consent: consent, memory: memory);
      await tester.pumpAndSettle();
      expect(switchValue(tester), isTrue);
      expect(find.text('기기 알림이 꺼져 있어 알림이 오지 않아요.'), findsOneWidget);
      expect(find.text('설정 열기'), findsOneWidget);

      await tester.tap(find.byType(AppSwitch));
      await tester.pumpAndSettle();
      expect(consent.value, isFalse);
      expect(switchValue(tester), isFalse);
      expect(memory.turnedOff, isTrue);
      expect(access.status, NotificationStatus.blocked);
      expect(
        find.text('알림을 껐어요. 술결의 광고성 정보 수신 동의 철회가 2026년 11월 9일 처리됐어요.'),
        findsOneWidget,
      );
      expect(find.text('폰 설정에서 술결 알림이 꺼져 있어요'), findsOneWidget);
    });

    testWidgets('a refusal on the phone saves no agreement and offers the '
        'phone\'s settings', (tester) async {
      final access = _Access()..phoneAnswer = NotificationStatus.blocked;
      final consent = _Consent();
      await pumpRow(tester, access, consent: consent);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AppSwitch));
      await tester.pumpAndSettle();
      expect(consent.value, isFalse);
      expect(switchValue(tester), isFalse);
      expect(find.text('설정 열기'), findsOneWidget);
      expect(find.text('폰 설정에서 술결 알림이 꺼져 있어요'), findsOneWidget);
    });

    testWidgets('says which half failed, and stays as it was', (tester) async {
      final access = _Access()..offline = true;
      final consent = _Consent();
      await pumpRow(tester, access, consent: consent);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AppSwitch));
      await tester.pumpAndSettle();
      expect(switchValue(tester), isFalse);
      expect(consent.value, isFalse);
      expect(find.text('알림을 켜지 못했어요. 잠시 후 다시 시도해 주세요.'), findsOneWidget);

      access.offline = false;
      consent.fail = true;
      await tester.tap(find.byType(AppSwitch));
      await tester.pumpAndSettle();
      expect(switchValue(tester), isFalse);
      expect(
        find.text('알림은 켰지만 수신 동의를 저장하지 못했어요. 잠시 후 다시 시도해 주세요.'),
        findsOneWidget,
      );

      consent.fail = false;
      await tester.tap(find.byType(AppSwitch));
      await tester.pumpAndSettle();
      expect(switchValue(tester), isTrue);

      // A withdrawal that was not saved leaves everything on.
      consent.fail = true;
      await tester.tap(find.byType(AppSwitch));
      await tester.pumpAndSettle();
      expect(switchValue(tester), isTrue);
      expect(access.status, NotificationStatus.on);
      expect(find.text('설정을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.'), findsOneWidget);
    });

    testWidgets('offers a retry when the state cannot be read', (tester) async {
      await pumpRow(tester, _Access(), consent: _Consent()..failLoad = true);
      await tester.pumpAndSettle();
      expect(find.text('다시 시도'), findsOneWidget);
      expect(find.byType(AppSwitch), findsNothing);
    });

    testWidgets('on the web it is the agreement alone', (tester) async {
      final consent = _Consent();
      await pumpRow(tester, null, consent: consent);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AppSwitch));
      await tester.pumpAndSettle();
      expect(consent.value, isTrue);
      expect(switchValue(tester), isTrue);
      expect(
        find.text('술결의 광고성 정보 수신 동의가 2026년 11월 9일 처리됐어요.'),
        findsOneWidget,
      );
    });

    testWidgets('coming back from the phone\'s prompt keeps the answer', (
      tester,
    ) async {
      final access = _Access()..prompt = Completer<void>();
      await pumpRow(tester, access);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(AppSwitch));
      await tester.pump();
      // The prompt takes the app away and back before the answer arrives.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      access.prompt!.complete();
      await tester.pumpAndSettle();

      expect(access.status, NotificationStatus.on);
      expect(switchValue(tester), isTrue);
    });

    testWidgets('offers the phone\'s settings when the phone refuses them, '
        'and reads the state again on coming back', (tester) async {
      final access = _Access(status: NotificationStatus.blocked);
      await pumpRow(tester, access);
      await tester.pumpAndSettle();
      expect(switchValue(tester), isFalse);
      expect(find.text('폰 설정에서 술결 알림이 꺼져 있어요'), findsOneWidget);

      await tester.tap(find.text('설정 열기'));
      await tester.pump();
      expect(access.settingsOpened, 1);

      access.status = NotificationStatus.off;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('설정 열기'), findsNothing);
      expect(switchValue(tester), isFalse);
    });
  });
}
