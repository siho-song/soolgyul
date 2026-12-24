/// The picture of a way a drink is served, by the way's key in the note's
/// questionnaire (음용 방식 · 음용 온도); null for a key with none.
String? servingPicture(String key) => switch (key) {
  'open_now' ||
  'breathing' ||
  'aeration' ||
  'decanting' ||
  'chilled' ||
  'room' ||
  'lukewarm' ||
  'warm' ||
  'neat' ||
  'rocks' ||
  'highball' ||
  'water' => 'assets/icons/serving/$key.webp',
  'mizuwari' => 'assets/icons/serving/water.webp',
  _ => null,
};
