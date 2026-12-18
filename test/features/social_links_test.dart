import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/friends/data/invite_link.dart';

void main() {
  const site = 'https://soolgyul.com';
  const token = 'abcdef0123456789abcdef0123456789';

  test('a shared bottle is the /share/ page with its own key', () {
    final link = InviteLinks.share.build(site, token);
    expect(link.toString(), 'https://soolgyul.com/share/#s=$token');
    expect(InviteLinks.share.parse(link, baseUrl: site), token);
    expect(
      InviteLinks.share.parse(
        Uri.parse('soolgyul://share?s=$token'),
        baseUrl: site,
      ),
      token,
    );
    expect(InviteLinks.share.parseInstallReferrer('s=$token'), token);
    // A friend invitation's key is not read.
    expect(InviteLinks.share.parseInstallReferrer('f=$token'), isNull);
  });

  test('a link gives its token whichever way it comes', () {
    expect(
      InviteLinks.parse(InviteLinks.share.build(site, token), baseUrl: site),
      token,
    );
    expect(InviteLinks.parseInstallReferrer('s=$token'), token);
  });

  test('a /friend/ link is no longer ours, on the site, in the app\'s own '
      'scheme or in a referrer', () {
    expect(
      InviteLinks.parse(Uri.parse('$site/friend/#f=$token'), baseUrl: site),
      isNull,
    );
    expect(
      InviteLinks.parse(Uri.parse('soolgyul://friend?f=$token'), baseUrl: site),
      isNull,
    );
    expect(InviteLinks.parseInstallReferrer('f=$token'), isNull);
    expect(InviteLinks.find('$site/friend/#f=$token', baseUrl: site), isNull);
  });

  test('our link is found in the words sent with it, and only ours', () {
    expect(
      InviteLinks.find(
        '이거 마셔 봐요\nhttps://soolgyul.com/share/#s=$token\n고마워요',
        baseUrl: site,
      ),
      token,
    );
    expect(
      InviteLinks.find(
        'https://example.com/share/#s=$token https://soolgyul.com/friend/#f=$token',
        baseUrl: site,
      ),
      isNull,
    );
    for (final text in <String?>[
      null,
      '',
      'soolgyul.com/share/#s=$token',
      'https://example.com/friend/#f=$token',
      'https://soolgyul.com/faq/',
    ]) {
      expect(InviteLinks.find(text, baseUrl: site), isNull, reason: '$text');
    }
  });

  test('a link is not read from another site, the sign-in callback, '
      'a card\'s claim or a referrer without its key', () {
    for (final link in <String>[
      'https://example.com/friend/#f=$token',
      'http://soolgyul.com/friend/#f=$token',
      'soolgyul://auth/callback?f=$token',
      'https://soolgyul.com/claim#s=a&r=b&n=c&t=d',
      'https://soolgyul.com/invite/#g=$token',
      'https://soolgyul.com/friend/',
      'https://soolgyul.com/friend/#f=',
      'https://soolgyul.com/share/#s=',
      'https://soolgyul.com/share/#f=$token',
    ]) {
      expect(InviteLinks.parse(Uri.parse(link), baseUrl: site), isNull);
    }
    expect(InviteLinks.parseInstallReferrer('utm_source=google-play'), isNull);
    expect(InviteLinks.parseInstallReferrer(null), isNull);
    expect(InviteLinks.parseInstallReferrer('g=$token'), isNull);
    expect(InviteLinks.parseInstallReferrer('f=${'x' * 101}'), isNull);
  });
}
