import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/features/app_gate/presentation/app_gate_view.dart';

const _app = Directionality(
  textDirection: TextDirection.ltr,
  child: Text('the app'),
);

const _open = AppGate(state: AppGateState.open, notice: null);
const _update = AppGate(state: AppGateState.updateRequired, notice: null);
AppGate _paused(String notice) =>
    AppGate(state: AppGateState.maintenance, notice: notice);

Future<void> _pump(
  WidgetTester tester,
  Future<AppGate> Function() load, {
  String? store = 'https://example.com/store',
}) => tester.pumpWidget(
  AppGateView(load: load, storeAddress: store, child: _app),
);

void main() {
  testWidgets('the app shows while the gate is asked, and stays when the '
      'answer cannot be had', (tester) async {
    final answer = Completer<AppGate>();
    await _pump(tester, () => answer.future);
    expect(find.text('the app'), findsOneWidget);

    answer.completeError(TimeoutException('offline'));
    await tester.pump();
    expect(find.text('the app'), findsOneWidget);
  });

  testWidgets('a version below the minimum is asked to update and cannot '
      'go on', (tester) async {
    await _pump(tester, () async => _update);
    await tester.pumpAndSettle();

    expect(find.text('the app'), findsNothing);
    expect(find.text('업데이트가 필요해요'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('app-gate-open-store')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('app-gate-ask-again')),
      findsNothing,
    );
  });

  testWidgets('a state newer than the app asks for the update that knows '
      'it', (tester) async {
    await _pump(
      tester,
      () async => const AppGate(state: AppGateState.unknown, notice: null),
    );
    await tester.pumpAndSettle();
    expect(find.text('the app'), findsNothing);
    expect(find.text('업데이트가 필요해요'), findsOneWidget);
  });

  testWidgets('without a store address the update is still asked for, '
      'without a button that leads nowhere', (tester) async {
    await _pump(tester, () async => _update, store: null);
    await tester.pumpAndSettle();
    expect(find.text('업데이트가 필요해요'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('app-gate-open-store')),
      findsNothing,
    );
  });

  testWidgets('a pause shows its notice; the app is back when asking again '
      'finds it over', (tester) async {
    var gate = _paused('오후 3시까지 점검해요.');
    await _pump(tester, () async => gate);
    await tester.pumpAndSettle();
    expect(find.text('잠시 점검 중이에요'), findsOneWidget);
    expect(find.text('오후 3시까지 점검해요.'), findsOneWidget);

    gate = _open;
    await tester.tap(find.byKey(const ValueKey<String>('app-gate-ask-again')));
    await tester.pumpAndSettle();
    expect(find.text('the app'), findsOneWidget);
  });

  testWidgets('a pause that begins while the app is open is met the next '
      'time the app comes to the front', (tester) async {
    var gate = _open;
    await _pump(tester, () async => gate);
    await tester.pumpAndSettle();
    expect(find.text('the app'), findsOneWidget);

    gate = _paused('점검 중이에요.');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('잠시 점검 중이에요'), findsOneWidget);
  });
}
