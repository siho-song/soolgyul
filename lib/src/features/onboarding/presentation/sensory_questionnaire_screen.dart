import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/kept_text.dart';
import '../../taste_card/data/taste_card_note_view_data.dart';

import '../adaptive/onboarding_aroma_menu.dart';
import '../../../core/sensory/sensory_gauges.dart';
import '../../../core/sensory/sensory_meanings.dart';
import '../../../core/sensory/sensory_question_flow.dart';
import '../../../core/sensory/revisit_intent.dart';
import '../data/often_aromas.dart';
import '../data/question_kind.dart';
import 'widgets/aroma_chips.dart';
import 'widgets/aroma_picture.dart';
import 'widgets/gyeol_card.dart';
import 'widgets/look_picker.dart';
import 'widgets/onboarding_choice_controls.dart';
import 'widgets/onboarding_layout.dart';
import 'sensory/revisit_tiles.dart';
import 'sensory/sensory_gauge.dart';
import 'sensory/sensory_question_copy.dart';
import 'sensory/sensory_review.dart';

/// What a record after the first asks beside 재음용 의사: the colour and the
/// texture its 테이스팅 노트 keeps, which are saved there once the record
/// exists. [chosen] holds the option kept under each field.
class SensoryRecordLook {
  const SensoryRecordLook({
    required this.choices,
    required this.chosen,
    required this.onChoose,
  });

  /// Empty for a kind of drink that notes neither.
  final List<TasteCardNoteChoiceViewData> choices;
  final Map<String, String> chosen;

  /// Called with the field and the option kept, or null when it is cleared.
  final void Function(String field, String? option) onChoose;
}

/// The header's 건너뛰기 for the current question: [id] is the stored unsure
/// option (`revisit:unsure`, `nose:unsure`) and keys the button.
typedef SensorySkip = ({String id, VoidCallback onPressed});

/// How far the questions are: the page shown, counted from 1, of how many.
typedef SensoryStep = ({int at, int of});

/// The channel from the question screen to the header: its 건너뛰기, and in
/// [step] how far the questions are. The screen clears the first a frame
/// after it leaves, so it remembers being disposed.
class SensorySkipNotifier extends ValueNotifier<SensorySkip?> {
  SensorySkipNotifier() : super(null);

  final step = ValueNotifier<SensoryStep>((at: 1, of: 5));

  bool _disposed = false;
  bool get isDisposed => _disposed;

  @override
  void dispose() {
    _disposed = true;
    step.dispose();
    super.dispose();
  }
}

/// The header's thin bar of the questions, one part a page, those reached in
/// brown.
class SensoryStepBar extends StatelessWidget {
  const SensoryStepBar({required this.step, super.key});

  final ValueListenable<SensoryStep> step;

  static const _height = 4.0;
  static const _gap = 5.0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SensoryStep>(
    valueListenable: step,
    builder: (context, value, _) => Semantics(
      label: '${value.of}단계 중 ${value.at}단계',
      child: Row(
        children: [
          for (var part = 1; part <= value.of; part++) ...[
            if (part > 1) const SizedBox(width: _gap),
            Expanded(
              child: AnimatedContainer(
                key: ValueKey('question-step:$part'),
                duration: AppDurations.standard,
                height: _height,
                decoration: BoxDecoration(
                  color: part <= value.at
                      ? AppColors.actionPrimary
                      : AppQuestionColors.stepAhead,
                  borderRadius: BorderRadius.circular(AppRadii.chip),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// 건너뛰기 at the header's right end while the shown question may be
/// skipped.
class SensorySkipHeaderAction extends StatelessWidget {
  const SensorySkipHeaderAction({required this.skip, super.key});

  final ValueListenable<SensorySkip?> skip;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SensorySkip?>(
    valueListenable: skip,
    builder: (context, value, _) => value == null
        ? const SizedBox.shrink()
        : TextButton(
            key: ValueKey(value.id),
            onPressed: value.onPressed,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s6),
              minimumSize: const Size.square(AppSizes.minimumTapTarget),
              foregroundColor: AppColors.actionPrimary,
              textStyle: AppTextStyles.menuItemTitle,
            ),
            child: const Text('건너뛰기', maxLines: 1),
          ),
  );
}

/// The first record and every record after it ask the same pages in the
/// same words: 재음용 의사, the aromas on the nose, the palate's gauges, the
/// finish's, and the review page, whose button says 저장. On all but the
/// first, 결이 brings a card that holds the page's answers.
///
/// A flow of one part alone ([SensoryQuestionFlow.only]) asks a saved
/// record's questions again, in a sheet with no header: the part's page,
/// then the review of that part's answers. It holds the record's other
/// answers too, kept as they were. A page after the first has 이전
/// under it, a part left with nothing to review ends on 완료, and the nose
/// question left with nothing picked is kept as skipped.
class SensoryQuestionnaireScreen extends StatefulWidget {
  const SensoryQuestionnaireScreen({
    required this.flow,
    required this.registry,
    required this.aromaMenu,
    required this.onChanged,
    required this.onComplete,
    this.kind = const QuestionKind(),
    this.skip,
    this.recordLook,
    super.key,
  });

  final SensoryQuestionFlow flow;
  final SensoryMeaningRegistry registry;
  final VoidCallback onChanged;
  final VoidCallback onComplete;

  /// The aroma menu of the drink's category and kind: 결이 brings the
  /// aromas the kind often has, and a sheet holds the others.
  final OnboardingAromaMenu aromaMenu;

  /// The drink's kind, which 결이 names.
  final QuestionKind kind;

  /// Where the screen publishes the header's 건너뛰기 and how far the
  /// questions are.
  /// The questions themselves no longer carry a 잘 모르겠어요 button.
  final SensorySkipNotifier? skip;

  /// Given, the first page is a record's: 재음용 의사 asked short, then the
  /// drink's colour and texture. Without it the first record's question
  /// stands as it is.
  final SensoryRecordLook? recordLook;

  @override
  State<SensoryQuestionnaireScreen> createState() =>
      _SensoryQuestionnaireScreenState();
}

class _SensoryQuestionnaireScreenState extends State<SensoryQuestionnaireScreen>
    with SingleTickerProviderStateMixin {
  SensoryQuestionFlow get _flow => widget.flow;
  SensoryPage get _page => _flow.current;

  /// Whether a saved record's questions are asked again.
  bool get _revising => _flow.only != null;

  /// Runs for a moment after the question changes. Until it ends 다음 and
  /// 건너뛰기 ignore taps: the second tap of a double tap was meant for the
  /// question that has just left, and would skip this one unread, or send
  /// the record from the last but one. Long enough to outlast a double tap.
  late final AnimationController _settling;

  @override
  void initState() {
    super.initState();
    _settling = AnimationController(vsync: this, duration: AppDurations.slow);
    // The next page's pictures come while this one is answered.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final aroma in _often) {
        AromaPicture.warm(context, aroma);
      }
    });
  }

  void _change(VoidCallback update) {
    setState(update);
    widget.onChanged();
  }

  String _aromaLabel(String key) => widget.registry.aromaLabel(key) ?? key;

  Widget _option({
    required String id,
    required String label,
    required bool selected,
    required VoidCallback onPressed,
  }) => OnboardingLargeOption(
    key: ValueKey(id),
    label: label,
    selected: selected,
    onPressed: () => _change(onPressed),
  );

  late final _often = oftenAromas(widget.kind, widget.aromaMenu);

  String get _oftenTitle => '${widget.kind.name}에서 자주 나는 향';

  /// The nose: the aromas the kind often has on 결이's card, and under it
  /// the way to the others.
  List<Widget> _nose() {
    void toggle(String key) => _change(() => _flow.toggleAroma(key));
    return [
      GyeolCard(
        pose: GyeolPose.sniff,
        heading: '$_oftenTitle을 가져왔어요',
        child: AromaChips(
          aromas: _often,
          selected: _flow.aromas,
          onToggle: toggle,
          keyPrefix: 'aroma:nose:',
          label: _aromaLabel,
        ),
      ),
      const SizedBox(height: AppSpacing.s10),
      AromaFinder(
        title: '다른 향 찾기',
        menu: widget.aromaMenu,
        often: _often,
        selected: _flow.aromas,
        onToggle: toggle,
        keyPrefix: 'aroma:nose:',
        label: _aromaLabel,
      ),
    ];
  }

  /// The record's first page: 재음용 의사, 색상 and 점성, each under a
  /// heading of the same size. A kind of drink that notes no colour or
  /// texture has 재음용 의사 alone.
  List<Widget> _recordRevisit(SensoryRecordLook look) {
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Semantics(
        header: true,
        child: KeptText(text, style: AppTextStyles.sectionTitle),
      ),
    );
    return [
      heading(RevisitQuestion.recordTitle),
      RevisitTiles(
        chosen: _flow.revisit,
        onChoose: (value) => _change(() => _flow.setRevisit(value)),
      ),
      for (final choice in look.choices) ...[
        const SizedBox(height: AppSpacing.xxl),
        heading(choice.label),
        Container(
          key: ValueKey('look:${choice.field}'),
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: questionCardDecoration,
          child: LookPicker(
            choice: choice,
            chosen: look.chosen[choice.field],
            liquid: lookColour(look.choices, look.chosen),
            onChoose: (option) =>
                _change(() => look.onChoose(choice.field, option)),
          ),
        ),
      ],
    ];
  }

  /// The gauges of the palate or the finish on 결이's card, and under it
  /// the aromas felt there, which may be left empty. A part asked again on
  /// its own has its gauges alone: those aromas are changed on the tasting
  /// note.
  List<Widget> _stage(AromaStage stage, List<SensoryGauge> gauges) {
    final finish = stage == AromaStage.finish;
    return [
      GyeolCard(
        pose: finish ? GyeolPose.savor : GyeolPose.yum,
        heading: finish ? '삼킨 뒤 남은 느낌도 적어 둘게요' : '막대를 밀면 제가 적어 둘게요',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s6),
          child: SensoryGaugeList(
            gauges: gauges,
            levelOf: _flow.level,
            onChoose: (axis, level) =>
                _change(() => _flow.chooseLevel(axis, level)),
          ),
        ),
      ),
      if (!_revising) ...[
        const SizedBox(height: AppSpacing.s10),
        AromaFinder(
          title: finish ? '삼킨 뒤에 남은 향' : '입안에서 느낀 향',
          note: '선택',
          menu: widget.aromaMenu,
          often: _often,
          oftenTitle: _oftenTitle,
          selected: _flow.aromasAt(stage),
          onToggle: (key) => _change(() => _flow.toggleAromaAt(stage, key)),
          keyPrefix: 'aroma:${stage.name}:',
          label: _aromaLabel,
        ),
      ],
    ];
  }

  List<Widget> _options() => switch (_page) {
    SensoryPage.revisit when widget.recordLook != null => _recordRevisit(
      widget.recordLook!,
    ),
    SensoryPage.revisit => [
      for (final (value, label) in RevisitQuestion.options)
        _option(
          id: 'revisit:${value.name}',
          label: label,
          selected: _flow.revisit == value,
          onPressed: () => _flow.setRevisit(value),
        ),
    ],
    SensoryPage.nose => _nose(),
    SensoryPage.palate => _stage(AromaStage.palate, _flow.gauges.palate),
    SensoryPage.finish => _stage(AromaStage.finish, _flow.gauges.finish),
    SensoryPage.review => [
      GyeolCard(
        pose: GyeolPose.frown,
        heading: '아쉬웠던 부분도 적어 둘게요',
        child: SensoryReview(
          flow: _flow,
          aromaLabel: _aromaLabel,
          onChanged: _change,
        ),
      ),
    ],
    SensoryPage.complete => [],
  };

  /// The header's 건너뛰기 for the page shown: 재음용 의사 and the nose alone
  /// are skipped, stored as unsure. The other pages may be left empty with
  /// 다음, so they have none.
  SensorySkip? get _currentSkip => switch (_page) {
    SensoryPage.revisit => (id: 'revisit:unsure', onPressed: _skipAsUnsure),
    SensoryPage.nose => (id: 'nose:unsure', onPressed: _skipAsUnsure),
    _ => null,
  };

  void _skipAsUnsure() {
    if (_settling.isAnimating) return;
    _change(
      () => _page == SensoryPage.revisit
          ? _flow.setRevisit(RevisitIntent.unsure)
          : _flow.skipNose(),
    );
    _advance();
  }

  /// Whether the nose page is shown with nothing picked and not skipped.
  bool get _nosePageIsEmpty =>
      _page == SensoryPage.nose && _flow.aromas.isEmpty && !_flow.noseSkipped;

  void _next() {
    if (_settling.isAnimating) return;
    // Asked again there is no 건너뛰기: the nose left empty is kept as skipped.
    if (_revising && _nosePageIsEmpty) {
      _skipAsUnsure();
    } else {
      _advance();
    }
  }

  void _advance() {
    FocusManager.instance.primaryFocus?.unfocus();
    // Asked again, the sheet closes over its last page as it stands.
    if (_revising && _flow.onLastQuestion) {
      widget.onComplete();
      return;
    }
    if (_page != SensoryPage.complete) {
      _change(_flow.next);
      unawaited(_settling.forward(from: 0));
    }
    if (_page == SensoryPage.complete) widget.onComplete();
  }

  /// The header listens to [SensoryQuestionnaireScreen.skip]; it is set
  /// after the frame so the header never rebuilds during this build.
  void _publishSkip(SensorySkip? value) {
    final target = widget.skip;
    if (target == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (target.isDisposed) return;
      if (value == null && target.value != _lastPublished) return;
      target.value = value;
      _lastPublished = value;
    });
  }

  SensorySkip? _lastPublished;

  /// The page shown among those the drink is asked. The review counts even
  /// while nothing is answered yet, so the bar keeps its parts.
  void _publishStep() {
    final target = widget.skip;
    if (target == null) return;
    final asked = [
      for (final page in SensoryPage.values)
        if (page == SensoryPage.review ||
            page != SensoryPage.complete && _flow.pages.contains(page))
          page,
    ];
    final at = asked.indexOf(_page) + 1;
    // Past the last question the bar stays as it was.
    if (at == 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!target.isDisposed) target.step.value = (at: at, of: asked.length);
    });
  }

  @override
  void dispose() {
    _publishSkip(null);
    _settling.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _publishSkip(_currentSkip);
    _publishStep();
    final copy = SensoryQuestionCopy(_page);
    final recordRevisit =
        _page == SensoryPage.revisit && widget.recordLook != null;
    return OnboardingStepScaffold(
      key: ValueKey('sensory-step:${_page.name}'),
      // Its sections carry their own headings.
      title: recordRevisit ? '' : copy.title,
      titleStyle: AppTextStyles.sectionTitle,
      description: recordRevisit ? '' : copy.description,
      childrenBuilder: (context, layout) => _options(),
      actionNote: _flow.waitsForSensation
          ? SensoryQuestionCopy.sensationRequired
          : null,
      primaryAction: OnboardingStepAction(
        key: const ValueKey('sensory-next'),
        label: switch (_page) {
          SensoryPage.review => '저장',
          _ when _revising && _flow.onLastQuestion => '완료',
          _ => '다음',
        },
        onPressed: _flow.canContinue || _page == SensoryPage.complete
            ? _next
            : null,
      ),
      secondaryAction: _revising && !_flow.onFirstQuestion
          ? OnboardingStepAction(
              key: const ValueKey('sensory-back'),
              label: '이전',
              onPressed: () => _change(_flow.back),
            )
          : null,
    );
  }
}
