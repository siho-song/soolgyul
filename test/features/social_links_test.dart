import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/friends/data/friend_link.dart';

void main() {
  const site = 'https://soolgyul.com';
  const token = 'abcdef0123456789abcdef0123456789';

  test('a friend invitation is the /friend/ page with its own key', () {
    final link = FriendLink.build(site, token);
    expect(link.toString(), 'https://soolgyul.com/friend/#f=$token');
    expect(FriendLink.parse(link, baseUrl: site), token);
    expect(
      FriendLink.parse(Uri.parse('soolgyul://friend?f=$token'), baseUrl: site),
      token,
    );
    expect(FriendLink.parseInstallReferrer('f=$token'), token);
  });

  test('a friend link is not read from another site, the sign-in callback, '
      'a card\'s claim or a referrer without its key', () {
    for (final link in <String>[
      'https://example.com/friend/#f=$token',
      'http://soolgyul.com/friend/#f=$token',
      'soolgyul://auth/callback?f=$token',
      'https://soolgyul.com/claim#s=a&r=b&n=c&t=d',
      'https://soolgyul.com/invite/#g=$token',
      'https://soolgyul.com/friend/',
      'https://soolgyul.com/friend/#f=',
    ]) {
      expect(FriendLink.parse(Uri.parse(link), baseUrl: site), isNull);
    }
    expect(FriendLink.parseInstallReferrer('utm_source=google-play'), isNull);
    expect(FriendLink.parseInstallReferrer(null), isNull);
    expect(FriendLink.parseInstallReferrer('g=$token'), isNull);
    expect(FriendLink.parseInstallReferrer('f=${'x' * 101}'), isNull);
  });
}
