import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/records/data/card_count.dart';

// How many cards the account has: what 기록하기 reads to tell a first record
// from the ones after it.

void main() {
  test('the count is unknown until read, kept once read, kept when a later '
      'read fails, and forgotten at sign-out', () async {
    var cards = 0;
    Object? failure;
    final container = ProviderContainer(
      overrides: [
        cardCountLoaderProvider.overrideWithValue(() async {
          if (failure case final failure?) throw failure;
          return cards;
        }),
      ],
    );
    addTearDown(container.dispose);
    final counter = container.read(cardCountProvider.notifier);

    expect(container.read(cardCountProvider), isNull);
    expect(await counter.load(), 0);
    expect(container.read(cardCountProvider), 0);

    cards = 1;
    expect(await counter.load(), 1);
    expect(container.read(cardCountProvider), 1);

    failure = StateError('offline');
    await expectLater(counter.load(), throwsStateError);
    expect(container.read(cardCountProvider), 1);

    counter.clear();
    expect(container.read(cardCountProvider), isNull);
  });

  test('without a loader nothing is read', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(await container.read(cardCountProvider.notifier).load(), isNull);
    expect(container.read(cardCountProvider), isNull);
  });
}
