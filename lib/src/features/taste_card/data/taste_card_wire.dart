import '../../../core/contract/api.g.dart' as wire;
import 'taste_card_answers_gateway.dart';
import 'taste_card_result.dart';
import 'taste_card_snapshot_view_data.dart';

/// The contract's card entities as the screens draw them. Reading the
/// server's answer is the generated `fromJson`; this only names the parts
/// the way the card's widgets use them.
abstract final class TasteCardWire {
  static TasteCardCreateOutcome outcome(wire.TasteCardOutcome outcome) =>
      switch (outcome) {
        wire.TasteCardFinal(:final result) => TasteCardFinalOutcome(
          TasteCardWire.result(result),
        ),
        wire.TasteCardRetry() => TasteCardRetryableOutcome(
          idempotencyKey: outcome.idempotencyKey,
          attemptRef: outcome.attemptRef,
          error: switch (outcome.errorCode) {
            wire.TasteCardRetryCode.catalogUnavailable =>
              TasteCardRetryError.catalogUnavailable,
            wire.TasteCardRetryCode.engineTemporarilyUnavailable ||
            wire.TasteCardRetryCode.unknown =>
              TasteCardRetryError.engineTemporarilyUnavailable,
          },
          retryAfter: switch (outcome.retryAfterMs) {
            final int ms => Duration(milliseconds: ms),
            null => null,
          },
        ),
      };

  static TasteCardResult result(wire.TasteCard card) {
    final conversion = card.conversion;
    return TasteCardResult(
      resultId: card.resultId,
      recordId: card.recordId,
      catalogItemId: card.alcoholIdentification.alcoholItemId,
      snapshotRef: card.snapshotRef,
      ownership: switch (card.ownershipState) {
        wire.TasteCardOwnership.anonymous => TasteCardOwnership.anonymous,
        wire.TasteCardOwnership.saved ||
        wire.TasteCardOwnership.unknown => TasteCardOwnership.saved,
      },
      viewData: _view(
        card.view,
        isWine:
            card.alcoholIdentification.category == wire.TasteCardCategory.wine,
      ),
      pendingConversion: conversion == null
          ? null
          : TasteCardPendingConversion(
              anonymousSessionId: conversion.anonymousSessionId,
              resultId: card.resultId,
              snapshotRef: card.snapshotRef,
              conversionToken: conversion.conversionToken,
            ),
      wire: card.toJson(),
    );
  }

  static TasteCardAnswers answers(wire.TasteCardAnswers answers) =>
      TasteCardAnswers(
        revisable: answers.revisable,
        touched: {
          for (final answer in answers.answers)
            answer.questionKey: ?answer.touched,
        },
        answers: <String, List<String>>{
          for (final answer in answers.answers)
            answer.questionKey: answer.selectedOptionKeys,
        },
      );

  /// The questions answered anew, by key, as the contract sends them.
  static List<wire.QuestionAnswer> answersSent(
    Map<String, List<String>> answers, {
    Map<String, Map<String, bool>> touched = const {},
  }) => <wire.QuestionAnswer>[
    for (final MapEntry(:key, :value) in answers.entries)
      wire.QuestionAnswer(
        questionKey: key,
        selectedOptionKeys: value,
        touched: touched[key],
      ),
  ];

  static TasteCardSnapshotViewData _view(
    wire.TasteCardView view, {
    bool isWine = false,
  }) {
    final product = view.product;
    final bite = view.bite;
    final image = product.imageReference;
    return TasteCardSnapshotViewData(
      product: TasteCardProductViewData(
        drinkNameSnapshot: product.drinkNameSnapshot,
        userName: product.userName,
        imageReference: image == null
            ? null
            : TasteCardImageReference(
                source: switch (image.source) {
                  wire.TasteCardImageSource.userPhoto =>
                    TasteCardImageSource.userPhoto,
                  wire.TasteCardImageSource.catalog =>
                    TasteCardImageSource.catalog,
                  wire.TasteCardImageSource.categoryFallback ||
                  wire.TasteCardImageSource.unknown =>
                    TasteCardImageSource.categoryFallback,
                },
                reference: image.reference,
              ),
        categoryLabel: product.categoryLabel,
        styleLabel: product.styleLabel,
        abvPercent: product.abvPercent?.toDouble(),
        isWine: isWine,
      ),
      bite: TasteCardBiteViewData(
        nickname: bite.nickname,
        tags: <TasteCardTagViewData>[for (final tag in bite.tags) _tag(tag)],
        summary: bite.summary,
        brief: bite.brief,
        guide: switch (bite.guide) {
          final wire.TasteCardGuide guide => TasteCardWire.guide(guide),
          null => null,
        },
      ),
      positive: _paragraphs(view.positive),
      burden: _paragraphs(view.burden),
      balanced: _paragraphs(view.balanced),
      snapshotRef: view.metadata.snapshotRef,
      recordedAt: view.metadata.generatedAt.toUtc(),
      note: switch (view.note) {
        final wire.TasteCardNote note => TasteCardWire.note(note),
        null => null,
      },
    );
  }

  /// The 다음 술 가이드 a card stored before it left the card.
  static TasteCardGuideViewData guide(wire.TasteCardGuide guide) =>
      TasteCardGuideViewData(
        head: guide.head,
        picks: <TasteCardGuidePickViewData>[
          for (final pick in guide.picks)
            TasteCardGuidePickViewData(
              country: pick.country,
              place: pick.place,
              keyword: pick.keyword,
              words: <TasteCardGuideWordViewData>[
                for (final word
                    in pick.words ?? const <wire.TasteCardGuideWord>[])
                  TasteCardGuideWordViewData(
                    text: word.text,
                    term: _term(word.term),
                  ),
              ],
              labelWord: pick.labelWord,
              note: pick.note,
              term: _term(pick.term),
            ),
        ],
        tip: guide.tip,
        levels: <TasteCardGuideLevelViewData>[
          for (final level in guide.levels)
            TasteCardGuideLevelViewData(
              label: level.label,
              mark: level.mark,
              range: level.range,
              word: level.word,
              term: _term(level.term),
            ),
        ],
        // A line with no word to show is left out.
        profile: <TasteCardGuideProfileLineViewData>[
          for (final line
              in guide.profile ?? const <wire.TasteCardGuideProfileLine>[])
            if (line.words.isNotEmpty)
              TasteCardGuideProfileLineViewData(
                label: line.label,
                words: line.words,
              ),
        ],
      );

  static TasteCardTagViewData _tag(wire.TasteCardTag tag) =>
      TasteCardTagViewData(
        label: tag.label,
        kind: switch (tag.kind) {
          wire.CardTagKind.liked => TasteCardTagKind.liked,
          wire.CardTagKind.less => TasteCardTagKind.less,
          wire.CardTagKind.burden => TasteCardTagKind.burden,
          wire.CardTagKind.more => TasteCardTagKind.more,
          wire.CardTagKind.fine ||
          wire.CardTagKind.unknown => TasteCardTagKind.fine,
        },
        term: _term(tag.term),
      );

  static TasteCardTermViewData? _term(wire.TasteCardTerm? term) => term == null
      ? null
      : TasteCardTermViewData(
          word: term.word,
          label: term.label,
          kind: term.kind,
          description: term.description,
          key: term.key,
        );

  static List<TasteCardParagraphViewData> _paragraphs(
    List<wire.TasteCardParagraph> paragraphs,
  ) => <TasteCardParagraphViewData>[
    for (final paragraph in paragraphs)
      TasteCardParagraphViewData(
        answer: paragraph.answer,
        text: paragraph.text,
        terms: <TasteCardTermViewData>[
          for (final term in paragraph.terms ?? const <wire.TasteCardTerm>[])
            ?_term(term),
        ],
      ),
  ];

  /// 테이스팅 노트. A part with nothing to show (a look group or a serving
  /// slot without options, a blank line) is left out.
  static TasteCardNoteViewData note(wire.TasteCardNote note) {
    final appearance = note.appearance;
    final looks = <TasteCardNoteChoiceViewData>[
      for (final group
          in appearance?.groups ?? const <wire.TasteCardNoteLook>[])
        if (group.options.isNotEmpty) _look(group),
    ];
    final serving = note.serving;
    final words = note.words;
    final wordGroups = <TasteCardNoteWordGroupViewData>[
      for (final group
          in words?.groups ?? const <wire.TasteCardNoteWordGroup>[])
        TasteCardNoteWordGroupViewData(
          label: group.label,
          felts: switch (group.felt) {
            wire.TasteCardNoteWordFelt.liked => const <TasteCardNoteFelt>{
              TasteCardNoteFelt.liked,
            },
            wire.TasteCardNoteWordFelt.missed => const <TasteCardNoteFelt>{
              TasteCardNoteFelt.less,
              TasteCardNoteFelt.more,
              TasteCardNoteFelt.burden,
            },
            wire.TasteCardNoteWordFelt.unknown => const <TasteCardNoteFelt>{},
          },
        ),
    ];
    return TasteCardNoteViewData(
      originalName: _text(note.originalName),
      facts: <TasteCardNoteFactViewData>[
        for (final fact in note.facts)
          TasteCardNoteFactViewData(label: fact.label, value: fact.value),
      ],
      nose: _groups(note.nose),
      balance: _gauges(note.balance),
      texture: _groups(note.texture),
      finishBalance: switch (note.finishBalance) {
        final List<wire.TasteCardNoteGauge> rows => _gauges(rows),
        null => null,
      },
      revisit: _text(note.revisit),
      appearance: appearance == null || looks.isEmpty
          ? null
          : TasteCardNoteAppearanceViewData(
              label: appearance.label,
              groups: looks,
            ),
      serving: serving == null || serving.options.isEmpty
          ? null
          : TasteCardNoteChoiceViewData(
              field: 'serving',
              label: serving.label,
              prompt: _text(serving.prompt),
              options: _options(serving.options),
            ),
      words: words == null || wordGroups.isEmpty
          ? null
          : TasteCardNoteWordsViewData(
              groups: wordGroups,
              revisit: words.revisit,
            ),
    );
  }

  static TasteCardNoteChoiceViewData _look(wire.TasteCardNoteLook group) {
    final options = _options(group.options);
    final chosen = group.chosen;
    return TasteCardNoteChoiceViewData(
      field: group.key.wire,
      label: group.label,
      prompt: _text(group.prompt),
      options: options,
      // A key that is none of the options chooses nothing.
      chosenKey: options.any((option) => option.key == chosen) ? chosen : null,
    );
  }

  static List<TasteCardNoteGroupViewData> _groups(
    List<wire.TasteCardNoteGroup> groups,
  ) => <TasteCardNoteGroupViewData>[
    for (final group in groups)
      TasteCardNoteGroupViewData(
        label: group.label,
        marks: <TasteCardNoteMarkViewData>[
          for (final mark in group.marks)
            TasteCardNoteMarkViewData(
              label: mark.label,
              felt: _felt(mark.felt),
              aromaKey: mark.aromaKey,
            ),
        ],
      ),
  ];

  static List<TasteCardNoteBalanceViewData> _gauges(
    List<wire.TasteCardNoteGauge> rows,
  ) => <TasteCardNoteBalanceViewData>[
    for (final row in rows)
      TasteCardNoteBalanceViewData(
        key: _text(row.key),
        label: row.label,
        mark: row.mark,
        word: _text(row.word),
        felt: switch (row.felt) {
          final wire.TasteCardNoteFelt felt => _felt(felt),
          null => null,
        },
        said: _text(row.said),
        level: row.level,
        ends: switch (row.ends) {
          [final String low, final String high]
              when low.trim().isNotEmpty && high.trim().isNotEmpty =>
            (low.trim(), high.trim()),
          _ => null,
        },
      ),
  ];

  /// 적당했어요 (fine) was an answer once; the note shows it as noticed.
  static TasteCardNoteFelt _felt(wire.TasteCardNoteFelt felt) => switch (felt) {
    wire.TasteCardNoteFelt.liked => TasteCardNoteFelt.liked,
    wire.TasteCardNoteFelt.less => TasteCardNoteFelt.less,
    wire.TasteCardNoteFelt.more => TasteCardNoteFelt.more,
    wire.TasteCardNoteFelt.burden => TasteCardNoteFelt.burden,
    wire.TasteCardNoteFelt.fine ||
    wire.TasteCardNoteFelt.noticed ||
    wire.TasteCardNoteFelt.unknown => TasteCardNoteFelt.noticed,
  };

  static final _swatch = RegExp(r'^#[0-9a-fA-F]{6}$');

  static List<TasteCardNoteOptionViewData> _options(
    List<wire.TasteCardNoteOption> options,
  ) => <TasteCardNoteOptionViewData>[
    for (final option in options)
      TasteCardNoteOptionViewData(
        key: option.key,
        label: option.label,
        icon: _text(option.icon),
        short: _text(option.short),
        swatch: switch (option.swatch) {
          final String hex when _swatch.hasMatch(hex) =>
            0xFF000000 | int.parse(hex.substring(1), radix: 16),
          _ => null,
        },
      ),
  ];

  /// A line the sheet can do without: null unless it has something to say.
  static String? _text(String? value) => switch (value?.trim()) {
    final String text when text.isNotEmpty => text,
    _ => null,
  };
}
