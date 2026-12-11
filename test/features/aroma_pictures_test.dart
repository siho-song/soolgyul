import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/onboarding/adaptive/onboarding_aroma_menu.dart';
import 'package:soolgyul/src/features/onboarding/presentation/widgets/aroma_picture.dart';

import '../support/sensory_fixtures.dart';

/// A chip's picture is a file named by its key, so an aroma a menu offers
/// without its picture would be drawn as a broken image, and a picture no
/// chip draws would only weigh on the bundle.
void main() {
  const folder = 'assets/icons/aromas';

  test('every aroma a reader may pick, which the server\'s menus draw, has '
      'its picture in the bundle, and the bundle holds no other', () {
    final files = {
      for (final file in Directory(folder).listSync().whereType<File>())
        file.path.replaceAll('\\', '/'),
    };
    final menus =
        readJsonAsset('catalog/sensory/aroma-menus.json')['menus']
            as Map<String, dynamic>;
    final inMenus = {
      for (final menu in menus.values)
        for (final group in (menu as Map)['groups'] as List)
          ...((group as Map)['aromas'] as List).cast<String>(),
    };
    expect(inMenus, offeredAromas().keys.toSet());
    expect(files, {for (final key in inMenus) '$folder/$key.webp'});
    for (final key in inMenus) {
      expect(OnboardingAromaChip(key).picture, '$folder/$key.webp');
    }
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('    - $folder/\n'),
    );
  });

  testWidgets('an aroma this build has no picture of keeps its room empty '
      'and reports no error', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: AromaPicture(
            OnboardingAromaChip('not_in_this_build'),
            size: 20,
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(AromaPicture)), const Size(20, 20));
  });
}
