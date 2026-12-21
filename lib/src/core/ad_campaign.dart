import 'browser_keep.dart';

/// The ad campaign a web visit came with: the address's `utm_campaign`, kept
/// in the browser so a page loaded again (or a visit back) still has it; a
/// newer campaign in the address replaces the kept one. `null` for a visit
/// that never came with one. Sent with a visitor's card so cards and their
/// claims can be counted by ad.
String? visitAdCampaign(Uri address, BrowserKeep keep) {
  const name = 'ad_campaign';
  final named = address.queryParameters['utm_campaign']?.trim() ?? '';
  if (named.isNotEmpty && named.length <= 100) {
    keep.write(name, named);
    return named;
  }
  final kept = keep.read(name);
  return kept is String && kept.isNotEmpty ? kept : null;
}
