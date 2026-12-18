/// What a notification the member tapped carries: what to open (`open`) and,
/// for a friends notice, which one it was and who or what it is about.
class NoticeTap {
  const NoticeTap(this.open, {this.kind, this.noticeId, this.friendId});

  /// The tap's data as the push sent it; null without `open`.
  static NoticeTap? fromData(Map<String, Object?> data) {
    final open = data['open'];
    if (open is! String) return null;
    String? text(String key) => switch (data[key]) {
      final String value when value.isNotEmpty => value,
      _ => null,
    };
    return NoticeTap(
      open,
      kind: text('kind'),
      noticeId: text('notice_id'),
      friendId: text('friend_id'),
    );
  }

  final String open;

  /// `friend_request` or `friend_made`; null on an old push.
  final String? kind;
  final String? noticeId;

  final String? friendId;
}
