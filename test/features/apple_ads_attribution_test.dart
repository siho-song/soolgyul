import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/features/ad_measurement/data/apple_ads_attribution.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('soolgyul/apple-ads');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<String> sent;
  late bool serverKeeps;
  late String? token;
  late String? accountId;

  AppleAdsAttribution attribution() => AppleAdsAttribution(
    SoolgyulApi((route, body, {query = const {}}) async {
      expect(route.name, 'apple-ads-attribution');
      expect(route.method, 'POST');
      sent.add(body['token']! as String);
      return <String, Object?>{'kept': serverKeeps};
    }, server: Uri.parse('https://example.test')),
    account: () => accountId,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    sent = <String>[];
    serverKeeps = true;
    token = 'apple-token';
    accountId = 'member-1';
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'attributionToken');
      return token;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('the token goes to the server until it keeps the answer, once an '
      'account', () async {
    serverKeeps = false;
    await attribution().keepOnce();
    await attribution().keepOnce();
    expect(sent, <String>['apple-token', 'apple-token']);

    serverKeeps = true;
    await attribution().keepOnce();
    await attribution().keepOnce();
    expect(sent, hasLength(3));

    // Another account on the same phone is its own member.
    accountId = 'member-2';
    await attribution().keepOnce();
    expect(sent, hasLength(4));
  });

  test('nothing is sent for a visitor or without a token', () async {
    accountId = null;
    await attribution().keepOnce();
    accountId = 'member-1';
    token = null;
    await attribution().keepOnce();
    expect(sent, isEmpty);
  });

  test('a failure is left for the next landing', () async {
    final failing = AppleAdsAttribution(
      SoolgyulApi(
        (route, body, {query = const {}}) async => throw const ApiFailure(null),
        server: Uri.parse('https://example.test'),
      ),
      account: () => accountId,
    );
    await failing.keepOnce();
    await attribution().keepOnce();
    expect(sent, <String>['apple-token']);
  });
}
