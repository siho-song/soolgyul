import 'browser_keep.dart';

/// Last tagged web visit. A direct reload does not extend its lifetime.
class AdVisit {
  const AdVisit({
    this.source,
    this.medium,
    this.campaign,
    this.content,
    required this.at,
  });

  final String? source;
  final String? medium;
  final String? campaign;
  final String? content;
  final DateTime at;

  static const lifetime = Duration(days: 7);
  static const _key = 'ad_visit_v2';
  static final _name = RegExp(r'^[\p{L}\p{N} _.-]{1,100}$', unicode: true);

  bool activeAt(DateTime time) =>
      !time.isBefore(at) && time.difference(at) < lifetime;

  static String? _tag(Object? raw) {
    final tag = raw is String ? raw.trim() : '';
    return _name.hasMatch(tag) ? tag : null;
  }

  static AdVisit? read(Uri address, BrowserKeep keep, {DateTime? now}) {
    final time = (now ?? DateTime.now()).toUtc();
    // Old single-name entries have no timestamp. Never refresh them on migration.
    if (keep.read('ad_campaign') != null) keep.remove('ad_campaign');
    final query = address.queryParameters;
    if (query.keys.any((name) => name.startsWith('utm_'))) {
      final visit = AdVisit(
        source: _tag(query['utm_source'])?.toLowerCase(),
        medium: _tag(query['utm_medium'])?.toLowerCase(),
        campaign: _tag(query['utm_campaign']),
        content: _tag(query['utm_content']),
        at: time,
      );
      if (visit.source == null &&
          visit.medium == null &&
          visit.campaign == null &&
          visit.content == null) {
        keep.remove(_key);
        return null;
      }
      keep.write(_key, {
        'source': visit.source,
        'medium': visit.medium,
        'campaign': visit.campaign,
        'content': visit.content,
        'at': time.toIso8601String(),
      });
      return visit;
    }
    final saved = keep.read(_key);
    if (saved is! Map || saved['at'] is! String) return null;
    final at = DateTime.tryParse(saved['at'] as String);
    if (at != null) {
      final visit = AdVisit(
        source: _tag(saved['source']),
        medium: _tag(saved['medium']),
        campaign: _tag(saved['campaign']),
        content: _tag(saved['content']),
        at: at,
      );
      if (visit.activeAt(time)) return visit;
    }
    keep.remove(_key);
    return null;
  }
}
