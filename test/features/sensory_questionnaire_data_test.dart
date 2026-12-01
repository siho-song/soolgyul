import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/contract/supabase_api_call.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/onboarding/data/aroma_chip_names.dart';
import 'package:soolgyul/src/features/onboarding/data/sensory_questionnaire_data.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_supabase.dart';
import '../support/sensory_fixtures.dart';

const _drinkId = '00000000-0000-4000-8000-000000000001';

const _selection = DrinkSelection.catalogMatch(
  CatalogDrink(
    id: _drinkId,
    displayName: '선택한 상품',
    // The questions are the server's choice, not this hint's.
    category: DrinkCategory.other,
  ),
);

// The questions of a record come from the server (getQuestionnaire): the
// app draws the menu, the gauges and the look it is given and chooses none
// of them.
void main() {
  late SupabaseClient client;
  late List<http.Request> requests;
  late Object? answer;
  late int status;

  setUp(() {
    requests = [];
    answer = servedQuestionnaire('wine', 'red_wine').toJson();
    status = 200;
    client = fakeSupabaseClient((request) async {
      requests.add(request);
      return http.Response(
        jsonEncode(answer),
        status,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
  });
  tearDown(() => client.dispose());

  Future<SensoryQuestionnaireData> load() => sensoryQuestionnaireFrom(
    SoolgyulApi(
      supabaseApiCall(client),
      server: Uri.parse('https://example.supabase.co'),
    ),
  )(_selection);

  test('asks the server for the drink\'s questionnaire and draws it as '
      'given', () async {
    final data = await load();
    final asked = requests.single;
    expect(asked.url.path, '/functions/v1/questionnaires');
    expect(jsonDecode(asked.body), {'drink_id': _drinkId});

    final served = servedQuestionnaire('wine', 'red_wine');
    expect(data.version, served.version);
    expect(
      [
        for (final group in data.aromaMenu.groups)
          [group.title, for (final chip in group.chips) chip.key],
      ],
      [
        for (final group in served.aromaMenu) [group.title, ...group.aromaKeys],
      ],
    );
    expect(data.gauges.palate.map((gauge) => gauge.axis), [
      'sweetness',
      'acidity',
      'body',
      'tannin',
    ]);
    final tannin = data.gauges.of('tannin')!;
    expect(tannin.levels, hasLength(5));
    expect(data.gauges.of('finish_character')!.ends, isNotNull);
    expect(data.registry.aromaLabel('cherry'), '체리');
    expect(data.registry.aromaKeys, containsAll(data.aromaMenu.keys));
    // The look: a colour by its swatch, a texture by its drawing.
    expect(data.appearance.map((choice) => choice.field), [
      'appearance',
      'appearance_texture',
    ]);
    final garnet = data.appearance.first.options.firstWhere(
      (option) => option.key == 'garnet',
    );
    expect(garnet.swatch, 0xFF932C2A);
    expect(data.appearance.last.options.first.icon, isNotNull);
  });

  test('a kind that notes no look is asked none', () async {
    answer = servedQuestionnaire('sake', 'junmai').toJson();
    expect((await load()).appearance, isEmpty);
  });

  test('the questionnaire names the aroma pictures a card finds by name', () {
    nameAromaChips((_) => null, const []);
    return load().then((_) {
      final byName = aromaChipByName.value;
      expect(byName['체리']?.picture, 'assets/icons/aromas/cherry.webp');
      expect(byName['붉은 체리'], isNull);
    });
  });

  test('the bundled dictionary names the same aromas as the server', () {
    // A phone names the pictures from its bundle before any questionnaire.
    expect(offeredAromas(), {
      for (final aroma in servedQuestionnaire('wine', 'red_wine').aromas)
        aroma.key: aroma.label,
    });
    expect(
      offeredAromas().keys.toList(),
      servedQuestionnaire('wine', 'red_wine').aromas.map((aroma) => aroma.key),
    );
  });

  test('a refusal reaches the questions\' retry', () async {
    status = 404;
    answer = {'error_code': 'catalog_item_not_found'};
    await expectLater(
      load(),
      throwsA(
        isA<ApiFailure>().having(
          (failure) => failure.code,
          'code',
          'catalog_item_not_found',
        ),
      ),
    );
  });
}
