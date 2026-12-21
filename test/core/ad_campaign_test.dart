import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/ad_campaign.dart';

import '../support/memory_browser_keep.dart';

void main() {
  test('the campaign in the address is kept, and a later page load without '
      'one still has it until a newer campaign replaces it', () {
    final keep = MemoryBrowserKeep();

    expect(visitAdCampaign(Uri.parse('https://app.test/'), keep), isNull);
    expect(
      visitAdCampaign(
        Uri.parse(
          'https://app.test/?utm_source=meta&utm_campaign=web_onboarding',
        ),
        keep,
      ),
      'web_onboarding',
    );
    expect(
      visitAdCampaign(Uri.parse('https://app.test/onboarding'), keep),
      'web_onboarding',
    );
    expect(
      visitAdCampaign(Uri.parse('https://app.test/?utm_campaign=winter'), keep),
      'winter',
    );
  });
}
