import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import '../../../design/app_tokens.dart';
import 'package:flutter/cupertino.dart'
    show CupertinoDatePicker, CupertinoDatePickerMode;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/format/abv.dart';
import '../../../core/kept_draft.dart';
import '../../../core/format/dates.dart';
import '../../../core/format/note_input.dart';
import '../../../core/format/server_length.dart';
import '../../../core/sensory/revisit_intent.dart';
import '../../../core/sensory/sensory_question_flow.dart';
import '../../../design/app_typography.dart';
import '../../../design/note_sheet_text.dart';
import '../../../navigation/app_router.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_colour_icon.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_sheet.dart';
import '../../../design/app_layout.dart';
import '../../../widgets/app_surface.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_term_tooltip.dart';
import '../../../widgets/app_text_field.dart';
import '../../../widgets/vintage_field.dart';
import '../../../widgets/app_chip.dart';
import '../../../widgets/app_star_rating.dart';
import '../../../widgets/drink_photo_placeholder.dart';
import '../../../widgets/serving_picture.dart';
import '../../../widgets/kept_text.dart';
import '../../../widgets/level_gauge.dart';
import '../../../widgets/paper_box.dart';
import '../../../widgets/text_underline.dart';
import '../../../widgets/word_wrapped_text.dart';
import '../../onboarding/presentation/widgets/aroma_picture.dart';
import '../../onboarding/data/often_aromas.dart';
import '../../onboarding/data/sensory_questionnaire_data.dart';
import '../../onboarding/presentation/widgets/aroma_chips.dart';
import '../../onboarding/presentation/widgets/look_picker.dart';
import '../../onboarding/presentation/widgets/sensory_inputs.dart'
    show SensoryGaugeList;
import '../../glossary/presentation/widgets/save_term_button.dart';
import '../../recording/presentation/widgets/drink_result_photo.dart';
import '../../records/data/record_price.dart';
import '../../records/data/tasting_note_gateway.dart';
import '../../records/presentation/widgets/record_memo_editor.dart';
import '../../records/presentation/widgets/record_price_editor.dart';
import '../../records/presentation/widgets/tasting_note_editor.dart';
import '../../taste_fit/data/taste_fit_gateway.dart';
import '../../taste_fit/presentation/widgets/taste_fit_badge.dart';
import 'widgets/taste_card_answers_editor.dart';
import 'widgets/taste_card_guide_parts.dart';
import 'widgets/taste_card_note_dialogs.dart';
import 'widgets/taste_card_note_opener.dart';
import '../data/taste_card_snapshot_view_data.dart';

part 'card/taste_card_actions.dart';
part 'card/taste_card_bite_section.dart';
part 'card/taste_card_common.dart';
part 'card/taste_card_drink_header.dart';
part 'card/taste_card_note_edit.dart';
part 'card/taste_card_note_edit_inputs.dart';
part 'card/taste_card_note_edit_senses.dart';
part 'card/taste_card_note_entries.dart';
part 'card/taste_card_note_form.dart';
part 'card/taste_card_note_glass.dart';
part 'card/taste_card_note_head.dart';
part 'card/taste_card_note_marks.dart';
part 'card/taste_card_note_paint.dart';
part 'card/taste_card_note_palette.dart';
part 'card/taste_card_note_bottle.dart';
part 'card/taste_card_note_parts.dart';
part 'card/taste_card_note_sheet.dart';
part 'card/taste_card_note_written.dart';
part 'card/taste_card_reason_section.dart';
part 'card/taste_card_tabs.dart';
part 'card/taste_card_visitor_ranking.dart';

enum TasteCardLoadState {
  loading,
  retryable,
  failure,

  /// A visitor without an account has made every card allowed for now.
  visitorLimit,

  /// A saved card whose record was deleted, here or on another phone.
  deleted,

  /// The web card the link carries is already another account's.
  claimTaken,

  /// The web card the link carries can no longer be taken into the app.
  claimExpired,
}

class TasteCardStatusScreen extends StatelessWidget {
  const TasteCardStatusScreen({
    required this.state,
    this.onRetry,
    this.onOpenApp,
    this.onLogin,
    this.onBack,
    this.onClose,
    this.savedCard = false,
    this.retryAt,
    super.key,
  });

  final TasteCardLoadState state;

  /// Past the visitor's limit, when a card may be made again; null when
  /// the server did not say.
  final DateTime? retryAt;
  final VoidCallback? onRetry;

  /// A deleted record cannot be tried again: the one button leads back
  /// where it was opened from.
  final VoidCallback? onBack;

  /// Past the visitor's limit trying again is refused again, so the one
  /// button leads on instead: on the web to the app ([onOpenApp]), in the
  /// app, which has no [onOpenApp], to its login ([onLogin]).
  final VoidCallback? onOpenApp;
  final VoidCallback? onLogin;

  /// A web card that will not come into the app says so with one 확인,
  /// which closes the page.
  final VoidCallback? onClose;

  /// Whether a saved card is being opened rather than a new one made.
  final bool savedCard;

  @override
  Widget build(BuildContext context) {
    final (title, body) = switch (state) {
      TasteCardLoadState.loading when savedCard => (
        '한잔 카드를 불러오고 있어요',
        '잠시만 기다려 주세요.',
      ),
      // A saved card that a dead connection kept from opening.
      TasteCardLoadState.retryable when savedCard => (
        ConnectionFailureWords.title,
        ConnectionFailureWords.description,
      ),
      TasteCardLoadState.deleted => ('삭제된 기록이에요.', null),
      _ when savedCard => ('한잔 카드를 불러오지 못했어요', '잠시 후 다시 시도해 주세요.'),
      // A card being made says only that: the title stands alone.
      TasteCardLoadState.loading => ('나만의 술결을 분석하고 있어요', null),
      // The server asked to be tried again, or the connection failed.
      TasteCardLoadState.retryable => (
        ConnectionFailureWords.title,
        '작성한 내용은 안전하게 보관 중이에요.\n다시 시도해 주세요.',
      ),
      TasteCardLoadState.failure => (
        '한잔 카드를 완성하지 못했어요',
        '입력한 내용은 저장되어 있어요.\n잠시 후 다시 시도해 주세요.',
      ),
      TasteCardLoadState.visitorLimit => (
        '지금은 카드를 더 만들 수 없어요',
        '술결 앱에서는 계속 기록하고\n카드를 모아둘 수 있어요.',
      ),
      TasteCardLoadState.claimTaken => ('이미 다른 계정을 통해\n앱으로 가져간 카드예요.', null),
      TasteCardLoadState.claimExpired => ('앱으로 가져올 수 있는\n기간이 지난 카드예요.', null),
    };
    // Past the visitor's limit, when the next card may be made comes first.
    final retryLine = state == TasteCardLoadState.visitorLimit
        ? switch (retryAt) {
            final at? =>
              '${formatKoreanMoment(at, DateTime.now())}부터 다시 만들 수 있어요.',
            null => '잠시 후 다시 시도해 주세요.',
          }
        : null;
    final lines = <String>[?retryLine, ?body];
    final (actionKey, actionLabel, onAction) = switch (state) {
      TasteCardLoadState.visitorLimit when onOpenApp != null => (
        'taste-card-limit-open-app',
        '앱에서 계속하기',
        onOpenApp,
      ),
      TasteCardLoadState.visitorLimit => (
        'taste-card-limit-login',
        '로그인하고 계속하기',
        onLogin,
      ),
      TasteCardLoadState.deleted => ('taste-card-deleted-back', '돌아가기', onBack),
      TasteCardLoadState.claimTaken || TasteCardLoadState.claimExpired => (
        'taste-card-claim-close',
        '확인',
        onClose,
      ),
      _ => ('taste-card-retry', '다시 시도', onRetry),
    };
    return PopScope<Object?>(
      // While a new card is being made the page cannot be swiped away:
      // the request is already sent, and answers changed behind it would
      // send a second one. A saved card being opened can be left.
      canPop: state != TasteCardLoadState.loading || savedCard,
      // The page's own ground shows behind the words, as on every page.
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (state == TasteCardLoadState.loading)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 28),
                    child: CircularProgressIndicator(
                      color: _TasteCardColors.wine,
                    ),
                  ),
                KeptText(
                  title,
                  textAlign: TextAlign.center,
                  style: _TasteCardText.headline,
                ),
                if (lines.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 14),
                  for (final (index, line) in lines.indexed) ...<Widget>[
                    if (index > 0) const SizedBox(height: AppSpacing.sm),
                    KeptText(
                      line,
                      textAlign: TextAlign.center,
                      style: _TasteCardText.body,
                    ),
                  ],
                ],
                if (state != TasteCardLoadState.loading) ...<Widget>[
                  const SizedBox(height: 30),
                  AppButton(
                    key: ValueKey<String>(actionKey),
                    label: actionLabel,
                    onPressed: onAction,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TasteCardScreen extends StatefulWidget {
  const TasteCardScreen({
    required this.viewData,
    this.onOpenApp,
    this.recordPrice,
    this.noteEntries,
    this.recordMemo,
    this.answers,
    this.noteOpener,
    this.keptNote,
    this.offerNoteForm = false,
    this.visitorRanking,
    this.onRankingOpened,
    this.closeRankingOnAppTap = false,
    this.onReopenApp,
    super.key,
  });

  /// On the web, with [onOpenApp]: the bar opens a sheet where the visitor
  /// picks price bands and sees the bottles that fit, the first two hidden,
  /// over the button that opens the app. Null, or bands that cannot be had,
  /// leave the blurred peek and the bar that opens the app.
  final VisitorRankingAsk? visitorRanking;

  /// Told each time the ranking's sheet opens, to count it.
  final VoidCallback? onRankingOpened;

  /// On iOS, keep a direct path to the card for visitors returning from the store.
  final bool closeRankingOnAppTap;
  final VoidCallback? onReopenApp;

  /// Where the note's changes not yet kept by 완료 wait on the phone, so
  /// that the note's form opens on them again; null keeps none.
  final KeptDraft? keptNote;

  /// On a card just made that its owner may write on: the first visit to
  /// the 테이스팅 노트 offers to fill in the rest of it now.
  final bool offerNoteForm;

  /// The card the server wrote.
  final TasteCardSnapshotViewData viewData;

  /// Opens the web visitor's card in the app, including from the ranking sheet.
  final VoidCallback? onOpenApp;

  /// The app record's 구매 정보 under the drink; null shows none.
  final RecordPriceEditor? recordPrice;

  /// What the owner enters on the 테이스팅 노트 of a saved app record; null
  /// leaves the note read only, with no slot to write in.
  final TastingNoteEditor? noteEntries;

  /// The record's one-line memo, which the note shows and takes as its
  /// 한 줄 총평 when [noteEntries] is given.
  final RecordMemoEditor? recordMemo;

  /// The record's answers, which the owner corrects from the 테이스팅 노트
  /// when [noteEntries] is given. The note redraws a corrected part itself;
  /// the card is written again from the corrections when the note is left:
  /// for the 한잔 카드 tab, for another screen, or with the app.
  final TasteCardAnswersEditor? answers;

  /// The header's ⋮ menu asks through it for the 총평 or the price: the
  /// screen turns to its 테이스팅 노트 and opens that sheet there.
  final TasteCardNoteOpener? noteOpener;

  @override
  State<TasteCardScreen> createState() => _TasteCardScreenState();
}

class _TasteCardScreenState extends State<TasteCardScreen> {
  // A card with a 테이스팅 노트 opens on its own tab.
  var _tab = _CardTab.card;

  /// The card written again from corrected answers, shown until the parent
  /// hands the screen a card of its own.
  TasteCardSnapshotViewData? _rewritten;

  /// Whether the 한잔 카드 tab waits for the card to be written again.
  var _rewriting = false;

  /// Whether leaving the screen waits for it.
  var _leaving = false;

  /// Whether the question of a card that could not be written is up, over
  /// which nothing spins.
  var _askingToRetry = false;

  /// The app's router, whose back asks [_mayLeave] first; null on a screen
  /// shown outside it.
  AppRouter? _router;
  late final AppLifecycleListener _lifecycle;

  /// The web visitor's price bands and ranking; null in the app.
  _VisitorRanking? _visitor;

  TasteCardSnapshotViewData get _viewData => _rewritten ?? widget.viewData;

  bool get _hasCorrections => widget.answers?.hasPending ?? false;

  @override
  void initState() {
    super.initState();
    widget.answers?.addListener(_correctionsChanged);
    widget.noteOpener?.addListener(_noteAsked);
    _askVisitor();
    // The app may not come back: the corrections are sent as it goes.
    _lifecycle = AppLifecycleListener(
      onPause: () => unawaited(_rewriteInBackground()),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _router = AppRouterScope.maybeOf(context);
    _guardLeave();
  }

  @override
  void didUpdateWidget(covariant TasteCardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.answers != widget.answers) {
      oldWidget.answers?.removeListener(_correctionsChanged);
      widget.answers?.addListener(_correctionsChanged);
      _guardLeave();
    }
    if (oldWidget.noteOpener != widget.noteOpener) {
      oldWidget.noteOpener?.removeListener(_noteAsked);
      widget.noteOpener?.addListener(_noteAsked);
    }
    final snapshotRef = widget.viewData.snapshotRef;
    if (oldWidget.viewData.snapshotRef == snapshotRef) return;
    // Another card has bands and a ranking of its own.
    if (_rewritten?.snapshotRef != snapshotRef) _askVisitor();
    // The parent's card is the one to show; the card this screen had
    // written again keeps the screen as it stands.
    final sameCard = _rewritten?.snapshotRef == snapshotRef;
    _rewritten = null;
    if (!sameCard) _tab = _CardTab.card;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _visitor?.dispose();
    widget.answers?.removeListener(_correctionsChanged);
    widget.noteOpener?.removeListener(_noteAsked);
    widget.noteOpener?.endEditing();
    _draft?.dispose();
    if (_router?.leaveGuard == _mayLeave) _router?.leaveGuard = null;
    // Left some other way than back: the corrections are sent all the same.
    unawaited(widget.answers?.flush());
    super.dispose();
  }

  /// On the web, starts asking for the card's price bands.
  void _askVisitor() {
    _visitor?.dispose();
    _visitor = switch ((widget.onOpenApp, widget.visitorRanking)) {
      (_?, final ask?) => _VisitorRanking(ask)..addListener(_visitorChanged),
      _ => null,
    };
  }

  void _visitorChanged() {
    if (mounted) setState(() {});
  }

  /// The bar's step on the web: the ranking's sheet opens, from either tab,
  /// and asks for its first band.
  Future<void> _openRanking(VoidCallback onOpenApp) async {
    final visitor = _visitor;
    if (visitor == null) return;
    widget.onRankingOpened?.call();
    visitor.open();
    await showAppSheet<void>(
      context: context,
      builder: (sheet) => _RankingSheet(
        ranking: visitor,
        onOpenApp: () {
          if (widget.closeRankingOnAppTap) Navigator.of(sheet).pop();
          onOpenApp();
        },
      ),
    );
  }

  void _correctionsChanged() {
    if (!mounted) return;
    _guardLeave();
    // The swipe back is off while a correction waits.
    setState(() {});
  }

  /// The header's back and the system back ask [_mayLeave] first while a
  /// correction waits to be sent.
  void _guardLeave() {
    final router = _router;
    if (router == null) return;
    if (_hasCorrections || _editing) {
      router.leaveGuard = _mayLeave;
    } else if (router.leaveGuard == _mayLeave) {
      router.leaveGuard = null;
    }
  }

  /// Has the card written again from the corrected answers and shows the
  /// card that comes back; null with nothing corrected.
  Future<TasteCardRewrite?> _rewrite() async {
    final answers = widget.answers;
    if (answers == null || !answers.hasPending) return null;
    final rewrite = await answers.flush();
    if (mounted && rewrite.card != null) {
      setState(() => _rewritten = rewrite.card!.viewData);
    }
    return rewrite;
  }

  /// The form while the note is written; null while it is only read.
  _NoteDraft? _draft;

  /// Whether the note's form was offered already on this card.
  bool _offered = false;

  bool get _editing => widget.noteOpener?.editing ?? false;

  /// Back in edit mode: to the note, read; a form with changes asks first,
  /// and 그만두기 drops them.
  Future<void> _backToView() async {
    final opener = widget.noteOpener;
    // While 완료 keeps the form there is nothing to go back from yet.
    if (opener == null || !opener.editing || opener.saving) return;
    if (opener.dirty && (!mounted || !await confirmDiscardNote(context))) {
      return;
    }
    widget.keptNote?.forget();
    opener.endEditing();
  }

  /// Edit mode left, the note is read again from its top: the form's place
  /// down the page says nothing about the note that reads in its stead.
  void _noteToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The note's page holds the route's controller while it is on screen.
      final controller = mounted
          ? PrimaryScrollController.maybeOf(context)
          : null;
      if (controller == null || !controller.hasClients) return;
      unawaited(
        controller.animateTo(
          0,
          duration: AppDurations.standard,
          curve: Curves.easeOut,
        ),
      );
    });
  }

  /// The first visit to the note of a card just made offers its form.
  Future<void> _offerForm() async {
    if (_offered || !widget.offerNoteForm || _draft != null) return;
    _offered = true;
    if (!await offerNoteForm(context) || !mounted) return;
    await _startEditing();
  }

  /// The header asked for something: 수정 turns to the 테이스팅 노트 in
  /// edit mode (a card with no note opens its 총평), and 완료 or leaving
  /// ends edit mode, which the note then follows.
  void _noteAsked() {
    if (!mounted) return;
    _guardLeave();
    // The swipe back follows whether the form holds changes.
    setState(() {});
    final opener = widget.noteOpener;
    if (opener != null && !opener.editing && _draft != null) {
      setState(() {
        _draft!.dispose();
        _draft = null;
      });
      _noteToTop();
    }
    final slot = opener?.take();
    if (slot == null) return;
    if (_viewData.note == null) {
      unawaited(widget.recordMemo?.edit(context, title: '총평'));
      return;
    }
    unawaited(_startEditing());
    _selectTab(_CardTab.note);
  }

  /// Whether the form waits for what it opens with; a spinner stands over
  /// the page meanwhile.
  bool _starting = false;

  /// Turns the note into its form. Everything it opens with is read first
  /// (the entries, the price, the 총평 and the record's answers): a box
  /// opened blank because its words could not be read would be kept over
  /// them. One that cannot be read leaves the note as it is, and the notice
  /// tries again. A record whose answers cannot be changed (one answered
  /// under an older questionnaire) still has the rest of its note written.
  Future<void> _startEditing() async {
    final opener = widget.noteOpener;
    final entries = widget.noteEntries;
    if (opener == null || entries == null || _draft != null || _starting) {
      return;
    }
    // Written once, the note needs no offer to write it.
    _offered = true;
    setState(() => _starting = true);
    final answers = widget.answers;
    final note = _viewData.note;
    final failure = await _readForForm(entries, answers, note);
    if (!mounted) return;
    if (failure != null) {
      setState(() => _starting = false);
      showAppSnackBar(
        context,
        failureLine(failure, '테이스팅 노트를 불러오지 못했어요. 다시 시도해 주세요.'),
        actionLabel: '다시 시도',
        onAction: () {
          if (!mounted) return;
          unawaited(_startEditing());
          _selectTab(_CardTab.note);
        },
      );
      return;
    }
    final flow = answers == null || note == null
        ? null
        : await answers.startFlow(context, note);
    if (!mounted) return;
    // Changes the form held when the app was last closed come back.
    final resumed = await widget.keptNote?.read();
    if (!mounted) return;
    setState(() => _starting = false);
    if (_draft != null) return;
    final draft = _NoteDraft(
      entries: entries,
      opener: opener,
      answers: flow == null ? null : answers,
      flow: flow,
      kept: widget.keptNote,
      resumed: resumed,
    );
    setState(() => _draft = draft);
    opener
      ..onBack = _backToView
      ..beginEditing(() => draft.commit(context));
    draft.resume(resumed);
  }

  /// Reads what the form opens with, as far as it is not read; gives what
  /// the first read that failed failed with, or null.
  Future<Object?> _readForForm(
    TastingNoteEditor entries,
    TasteCardAnswersEditor? answers,
    TasteCardNoteViewData? note,
  ) async {
    final failures = await Future.wait<Object?>(<Future<Object?>>[
      entries.ensureRead(),
      ?widget.recordPrice?.ensureRead(),
      ?widget.recordMemo?.ensureRead(),
      // Answers without the note's words cannot be corrected, and are not
      // read.
      if (answers != null && note?.words != null) answers.ensureRead(),
    ]);
    return failures.nonNulls.firstOrNull;
  }

  void _selectTab(_CardTab tab) {
    // The note being written is left by its own 완료 or back, not by a tab.
    if (tab == _tab || (_editing && tab != _CardTab.note)) return;
    setState(() => _tab = tab);
    if (tab == _CardTab.card) unawaited(_rewriteForCardTab());
    if (tab == _CardTab.note) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_offerForm());
      });
    }
  }

  /// The note is left for the card: with answers corrected, the card tab
  /// waits for the card they make. One that could not be written leaves
  /// the old card and the corrections as they are, and says so.
  Future<void> _rewriteForCardTab() async {
    if (!_hasCorrections) return;
    setState(() => _rewriting = true);
    final rewrite = await _rewrite();
    if (!mounted) return;
    setState(() => _rewriting = false);
    switch (rewrite?.status) {
      case TasteCardRewriteStatus.failed:
        showAppSnackBar(
          context,
          TasteCardAnswersEditor.rewriteFailure(rewrite?.error),
          actionLabel: '다시 시도',
          onAction: () {
            if (mounted && _tab == _CardTab.card) {
              unawaited(_rewriteForCardTab());
            }
          },
        );
      case TasteCardRewriteStatus.conflicted:
        showAppSnackBar(context, TasteCardAnswersEditor.conflictNotice);
      default:
    }
  }

  /// The app goes to the background: the corrections are sent with nothing
  /// shown. A failure leaves them waiting.
  Future<void> _rewriteInBackground() async {
    final rewrite = await _rewrite();
    if (mounted && rewrite?.status == TasteCardRewriteStatus.conflicted) {
      showAppSnackBar(context, TasteCardAnswersEditor.conflictNotice);
    }
  }

  /// Whether the screen may be left: at once with nothing corrected,
  /// otherwise once the card is written again. One that cannot be written
  /// asks whether to try again or to leave without the corrections. A card
  /// that had changed elsewhere stays on screen, read again.
  Future<bool> _mayLeave() async {
    // Back in edit mode only leaves edit mode.
    if (_editing) {
      await _backToView();
      return false;
    }
    final answers = widget.answers;
    if (!mounted || answers == null || !answers.hasPending) return true;
    if (_leaving) return false;
    setState(() => _leaving = true);
    try {
      while (true) {
        final rewrite = await _rewrite();
        if (!mounted) return true;
        switch (rewrite?.status) {
          case TasteCardRewriteStatus.failed:
            setState(() => _askingToRetry = true);
            final retry = await showAppDialog<bool>(
              context: context,
              dismissible: false,
              builder: (_) => _RewriteFailedDialog(error: rewrite?.error),
            );
            if (!mounted) return true;
            setState(() => _askingToRetry = false);
            if (retry == null) return false;
            if (retry) continue;
            answers.discard();
            return true;
          case TasteCardRewriteStatus.conflicted:
            showAppSnackBar(context, TasteCardAnswersEditor.conflictNotice);
            return false;
          default:
            return true;
        }
      }
    } finally {
      if (mounted) setState(() => _leaving = false);
    }
  }

  /// A pop held back by the corrections goes on once [_mayLeave] allows.
  Future<void> _leave() async {
    if (!await _mayLeave() || !mounted) return;
    if (_router case final router?) {
      router.pop();
    } else {
      Navigator.of(context).pop();
    }
  }

  /// 술결 한입 (기록한 술 · 별명 · 태그 · 잘 맞았던 이유 · 아쉬웠던 이유) →
  /// 저장. A reason section with nothing to say is left out,
  /// heading and all.
  List<Widget> _buildSlivers(TasteCardSnapshotViewData viewData) {
    final reasons = <_Reasons>[
      if (viewData.positive.isNotEmpty)
        (key: 'positive', label: '좋았던 맛의 정체', paragraphs: viewData.positive),
      if (viewData.burden.isNotEmpty)
        (key: 'burden', label: '아쉬웠던 맛의 정체', paragraphs: viewData.burden),
      if (viewData.balanced.isNotEmpty)
        (key: 'balanced', label: '편안하게 다가왔던 이유', paragraphs: viewData.balanced),
    ];
    // On the web with price bands the card ends with its reasons: the
    // ranking is the bar's sheet.
    final ranked = _visitor?.unavailable == false;
    return <Widget>[
      const SliverToBoxAdapter(child: SizedBox(height: 22)),
      SliverToBoxAdapter(
        child: _BiteSection(
          bite: viewData.bite,
          reasons: reasons,
          product: viewData.product,
          recordedAt: viewData.recordedAt,
          recordPrice: widget.recordPrice,
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 28)),
      if (widget.onOpenApp case final onOpenApp? when !ranked)
        SliverToBoxAdapter(child: _TopDrinkTeaser(onPressed: onOpenApp)),
      const SliverToBoxAdapter(child: SizedBox(height: 34)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final viewData = _viewData;
    final note = viewData.note;
    final card = CustomScrollView(
      key: const ValueKey<String>('onboarding-page-scroll'),
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: _buildSlivers(viewData),
    );
    // The page's own ground shows through: the card paints no ground of its own.
    final page = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          children: <Widget>[
            // The note is written on a page of its own, with no tabs over it.
            if (note != null && !_editing)
              _CardTabBar(selected: _tab, onSelect: _selectTab),
            Expanded(
              child: note == null
                  ? card
                  : IndexedStack(
                      index: _tab.index,
                      sizing: StackFit.expand,
                      children: <Widget>[
                        _TabPage(
                          active: _tab == _CardTab.card,
                          child: _rewriting ? const _CardRewriting() : card,
                        ),
                        _TabPage(
                          active: _tab == _CardTab.note,
                          child: _NoteSheet(
                            note: note,
                            product: viewData.product,
                            recordedAt: viewData.recordedAt,
                            recordPrice: widget.recordPrice,
                            entries: widget.noteEntries,
                            recordMemo: widget.recordMemo,
                            answers: widget.answers,
                            draft: _draft,
                            // An entry left blank opens the form.
                            onWrite: widget.noteOpener == null
                                ? null
                                : () => unawaited(_startEditing()),
                          ),
                        ),
                      ],
                    ),
            ),
            if (widget.onReopenApp case final reopen?) ...[
              if (_visitor != null && !_visitor!.unavailable)
                TextButton(
                  key: const ValueKey<String>('ranking-sheet-button'),
                  onPressed: () => unawaited(_openRanking(reopen)),
                  child: const Text('내 취향 술 순위대로 보기'),
                ),
              _OpenAppBar(label: '설치한 앱에서 카드 열기', onPressed: reopen),
            ] else if (widget.onOpenApp case final onOpenApp?)
              switch (_visitor) {
                final visitor? when !visitor.unavailable => _OpenAppBar(
                  label: '내 취향 술 순위대로 보기',
                  opensApp: false,
                  onPressed: () => unawaited(_openRanking(onOpenApp)),
                ),
                _ => _OpenAppBar(onPressed: onOpenApp),
              },
          ],
        ),
      ),
    );
    return PopScope<Object?>(
      // A swipe back cannot wait for the card to be written again, so it
      // is off while a correction waits; any other back is held for it.
      canPop: !_hasCorrections && !_editing && !_leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Stack(
        children: <Widget>[
          // The form takes no touch while 완료 keeps it.
          AbsorbPointer(
            absorbing: widget.noteOpener?.saving ?? false,
            child: page,
          ),
          if ((_leaving && !_askingToRetry) || _starting)
            const Positioned.fill(child: _LeaveHeld()),
        ],
      ),
    );
  }
}
