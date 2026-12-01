import '../../../core/contract/api.g.dart';
import 'saved_terms.dart';

/// 나의 용어 사전 through the contract's getMySavedTerms and setMySavedTerm;
/// the server explains each term by the dictionary as it stands.
class ContractSavedTermsGateway implements SavedTermsGateway {
  const ContractSavedTermsGateway(this._api, {required this.account});
  final SoolgyulApi _api;

  /// The signed-in member's id; null for a visitor.
  final String? Function() account;

  @override
  String? get accountId => account();

  @override
  Future<List<SavedTerm>> load() async =>
      savedTermsOf(await _api.getMySavedTerms());

  @override
  Future<List<SavedTerm>> setSaved(String key, {required bool saved}) async =>
      savedTermsOf(await _api.setMySavedTerm(key: key, saved: saved));
}

/// The terms of a server answer, as the list shows them.
List<SavedTerm> savedTermsOf(SavedTermsAnswer answer) => <SavedTerm>[
  for (final term in answer.terms)
    SavedTerm(
      key: term.key,
      label: term.label,
      kind: term.kind,
      description: term.description,
      intro: term.intro,
      own: term.own,
      parts: <SavedStyle>[
        for (final part in term.parts)
          SavedStyle(
            key: part.key,
            label: part.label,
            description: part.description,
          ),
      ],
      drinks: <TermDrink>{
        for (final drink in TermDrink.values)
          if (term.categories.any((category) => category.wire == drink.wire))
            drink,
      },
    ),
];
