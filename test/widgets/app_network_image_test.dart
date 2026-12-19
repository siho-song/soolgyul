import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/widgets/app_network_image.dart';

void main() {
  final load = fromServer(Uri.parse('https://project.supabase.co'));

  String addressOf(String url) => (load(url) as NetworkImage).url;

  test('a product photo sent relative to the server loads from the server', () {
    expect(
      addressOf(
        '/storage/v1/object/public/alcohol-product-images/whisky/a.webp',
      ),
      'https://project.supabase.co/storage/v1/object/public/alcohol-product-images/whisky/a.webp',
    );
  });

  test('a full address loads as it is', () {
    const profile =
        'https://project.supabase.co/storage/v1/object/public/soolgyul-profile/u/p.png';
    expect(addressOf(profile), profile);
    expect(
      addressOf('https://cdn.example.com/x.jpg'),
      'https://cdn.example.com/x.jpg',
    );
  });
}
