import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/errors/connection_failure.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/app_start.dart';
import 'package:soolgyul/src/core/errors/error_report.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/widgets/app_brand_logo.dart';
import 'package:soolgyul/src/widgets/app_paper.dart';
import 'package:soolgyul/src/widgets/app_splash.dart';

import '../support/app_test_harness.dart';

void main() {
  testWidgets('with the splash, 결이 walks on the paper and the app '
      'opens only once it has been shown, however fast it was ready', (
    tester,
  ) async {
    await tester.pumpWidget(
      AppStart(
        splash: true,
        start: () async => const Directionality(
          textDirection: TextDirection.ltr,
          child: Text('the app'),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('app-splash')), findsOneWidget);
    // On the web the browser's tab shows the address while this is empty.
    expect(tester.widget<Title>(find.byType(Title)).title, '술결');
    expect(
      tester
          .widgetList<Image>(find.byType(Image))
          .map((image) => (image.image as AssetImage).assetName),
      [AppSplash.walkAsset, AppBrandLogo.assetPath],
    );
    expect(find.byType(AppPaper), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1300));
    expect(find.text('the app'), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('the app'), findsOneWidget);
  });

  testWidgets('a start that fails is said and reported, and trying again '
      'opens the app', (tester) async {
    final reported = <(Object, String)>[];
    addTearDown(
      captureErrorReports((error, _, where) => reported.add((error, where))),
    );
    var attempts = 0;
    await tester.pumpWidget(
      AppStart(
        start: () async {
          attempts += 1;
          if (attempts == 1) throw StateError('secure storage refused');
          return const Directionality(
            textDirection: TextDirection.ltr,
            child: Text('the app'),
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('앱을 시작하지 못했어요'), findsOneWidget);
    // A failure inside the phone does not blame the connection.
    expect(find.text('다시 시도해 주세요.'), findsOneWidget);
    expect(find.textContaining('네트워크'), findsNothing);
    expect(reported.single.$2, 'start');
    expect(reported.single.$1, isA<StateError>());

    await tester.tap(find.byKey(const ValueKey<String>('app-start-retry')));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.text('the app'), findsOneWidget);
    expect(find.text('앱을 시작하지 못했어요'), findsNothing);
  });

  testWidgets('a start the connection failed says the connection, and is '
      'not reported', (tester) async {
    final reported = <Object>[];
    addTearDown(captureErrorReports((error, _, _) => reported.add(error)));
    await tester.pumpWidget(
      AppStart(start: () async => throw ConnectionFailure('no route')),
    );
    await tester.pumpAndSettle();
    expect(find.text('네트워크 연결이 불안정해요'), findsOneWidget);
    expect(find.text('연결을 확인한 뒤 다시 시도해 주세요.'), findsOneWidget);
    expect(find.text('앱을 시작하지 못했어요'), findsNothing);
    expect(reported, isEmpty);
  });

  testWidgets('a part of a screen that cannot be drawn is replaced by a '
      'plain sentence', (tester) async {
    await tester.pumpWidget(
      brokenView(FlutterErrorDetails(exception: StateError('build'))),
    );
    expect(find.textContaining('화면을 표시하지 못했어요'), findsOneWidget);
  });

  testWidgets('the app text keeps its own scale whatever the phone setting', (
    tester,
  ) async {
    useTestViewport(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      const App(sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire),
    );
    await tester.pumpAndSettle();
    final page = tester.element(find.byType(Scaffold).first);
    expect(
      MediaQuery.textScalerOf(page),
      const TextScaler.linear(appTextScale),
    );

    // The start screen, before the app is ready, keeps it too.
    await tester.pumpWidget(
      AppStart(start: () => Future<Widget>.error(StateError('offline'))),
    );
    await tester.pumpAndSettle();
    expect(
      MediaQuery.textScalerOf(tester.element(find.text('다시 시도'))),
      const TextScaler.linear(appTextScale),
    );
  });

  testWidgets('the phone draws its clock and signal marks dark over the app, '
      'again after a dark screen closes', (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      AppStart(
        start: () async => MaterialApp(
          navigatorKey: navigator,
          home: const Scaffold(body: Text('the app')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark);
    expect(SystemChrome.latestStyle?.statusBarBrightness, Brightness.light);

    // The label camera is such a screen: it asks for light marks.
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: ColoredBox(color: Colors.black, child: SizedBox.expand()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.light);

    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark);
    expect(SystemChrome.latestStyle?.statusBarBrightness, Brightness.light);
  });
}
