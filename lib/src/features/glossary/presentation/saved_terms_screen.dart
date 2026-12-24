import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/async_shown.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_filter_chip.dart';
import '../../../widgets/app_colour_icon.dart';
import '../../../widgets/app_icon_button.dart';
import '../../../widgets/app_page_scroll_view.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_tap_slop.dart';
import '../../../widgets/kept_text.dart';
import '../data/saved_terms.dart';
import '../data/saved_terms_provider.dart';

/// The page with no term saved, and where terms are saved from.
const String savedTermsEmpty =
    '저장한 용어가 아직 없어요.\n술결 카드나 술 정보의 용어를 누르면 담을 수 있어요.';

/// 나의 용어 사전: the terms the reader saved from help balloons, newest
/// first, each with its explanation. The chips keep the terms of one drink,
/// or those every drink shares; a term's save mark takes it out.
class SavedTermsScreen extends ConsumerStatefulWidget {
  const SavedTermsScreen({super.key});

  @override
  ConsumerState<SavedTermsScreen> createState() => _SavedTermsScreenState();
}

class _SavedTermsScreenState extends ConsumerState<SavedTermsScreen> {
  /// `null` shows every term.
  TermDrink? _drink;
  final Set<String> _removing = <String>{};

  /// Takes out what [keys] name and offers to put it back: one term, one
  /// style of a place, or a place with every style saved under it.
  Future<void> _remove(String id, List<String> keys) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final providers = ProviderScope.containerOf(context, listen: false);
    final terms = ref.read(savedTermsProvider.notifier);
    setState(() => _removing.add(id));
    try {
      // Taking a place out takes its styles with it: one request does.
      await terms.setSaved(id, saved: false);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          appSnackBar(
            '나의 용어 사전에서 뺐어요.',
            actionLabel: '실행 취소',
            onAction: () => _restore(id, keys, providers, messenger),
          ),
        );
    } catch (error) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(appSnackBar(failureLine(error, '빼지 못했어요. 다시 시도해 주세요.')));
    } finally {
      if (mounted) setState(() => _removing.remove(id));
    }
  }

  /// Puts back what [_remove] took out. The notice outlives the screen, so
  /// this works through the [providers] and [messenger] it was handed, and
  /// only marks the row while the screen is still there.
  Future<void> _restore(
    String id,
    List<String> keys,
    ProviderContainer providers,
    ScaffoldMessengerState? messenger,
  ) async {
    final terms = providers.read(savedTermsProvider.notifier);
    if (mounted) setState(() => _removing.add(id));
    try {
      for (final key in keys) {
        await terms.setSaved(key, saved: true);
      }
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(appSnackBar('나의 용어 사전에 다시 담았어요.', success: true));
    } catch (error) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(appSnackBar(failureLine(error, '담지 못했어요. 다시 시도해 주세요.')));
    } finally {
      if (mounted) setState(() => _removing.remove(id));
    }
  }

  /// Pulled down: the terms on screen stay while the list is read again,
  /// and stay if it cannot be, with a notice saying so. With nothing on
  /// screen the page shows its own failure and retry.
  Future<void> _refresh() async {
    try {
      ref.invalidate(savedTermsProvider);
      await ref.read(savedTermsProvider.future);
    } catch (error) {
      if (!mounted || shownValue(ref.read(savedTermsProvider)) == null) return;
      showAppSnackBar(
        context,
        failureLine(error, '나의 용어 사전을 새로 불러오지 못했어요. 잠시 후 다시 시도해 주세요.'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(savedTermsProvider);
    final all = shownValue(saved);
    final shown = all == null
        ? const <SavedTerm>[]
        : <SavedTerm>[
            for (final term in all)
              if (_drink == null || term.drinks.contains(_drink)) term,
          ];
    return AppPageScrollView(
      bottomPadding: AppSpacing.xxxl,
      onRefresh: _refresh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppTapSlop(
            slop: AppFilterChip.rowTapSlop,
            along: Axis.horizontal,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenX,
              ),
              child: Row(
                children: <Widget>[
                  for (final (drink, label) in <(TermDrink?, String)>[
                    (null, '전체'),
                    for (final drink in TermDrink.values) (drink, drink.label),
                  ]) ...<Widget>[
                    AppFilterChip(
                      key: ValueKey<String>(
                        'saved-terms-filter-${drink?.wire ?? 'all'}',
                      ),
                      label: label,
                      filled: true,
                      selected: _drink == drink,
                      onPressed: () => setState(() => _drink = drink),
                    ),
                    const SizedBox(width: AppSpacing.s6),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenX),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (all != null)
                  Padding(
                    padding: const EdgeInsets.only(
                      left: AppSpacing.xs,
                      bottom: AppSpacing.s10,
                    ),
                    child: Text(
                      '총 ${shown.length}개',
                      style: AppTextStyles.listCount,
                    ),
                  ),
                if (all == null && saved.hasError)
                  AppErrorView(
                    title: '나의 용어 사전을 불러오지 못했어요',
                    error: saved.error,
                    onRetry: () => ref.invalidate(savedTermsProvider),
                  )
                else if (all == null)
                  const AppLoadingView(semanticsLabel: '나의 용어 사전 불러오는 중')
                else if (shown.isEmpty)
                  // The same words whether nothing is saved or nothing
                  // under the chosen chip.
                  // Terms are kept from the help balloons, which open
                  // from no page of their own: the line says where.
                  const AppEmptyView(message: savedTermsEmpty)
                else
                  AppCard(
                    children: <Widget>[
                      for (final term in shown)
                        _SavedTermSection(
                          key: ValueKey<String>('saved-term-${term.key}'),
                          term: term,
                          onRemove: _removing.contains(term.key)
                              ? null
                              : () => _remove(term.key, <String>[
                                  // What was saved, oldest first, to save again.
                                  for (final part in term.parts.reversed)
                                    part.key,
                                  if (term.own) term.key,
                                ]),
                          onRemovePart: (part) => _removing.contains(part.key)
                              ? null
                              : () => _remove(part.key, <String>[part.key]),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One saved term on the card: its name with its kind and the drinks it
/// belongs to beside it, and the explanation. A
/// place shows its own explanation and then each style the reader saved of
/// it, each with its own save mark.
class _SavedTermSection extends StatelessWidget {
  const _SavedTermSection({
    required this.term,
    required this.onRemove,
    required this.onRemovePart,
    super.key,
  });

  final SavedTerm term;
  final VoidCallback? onRemove;
  final VoidCallback? Function(SavedStyle part) onRemovePart;

  @override
  Widget build(BuildContext context) {
    final filedUnder = <String>[
      term.kind,
      for (final drink in TermDrink.values)
        if (term.drinks.contains(drink)) drink.label,
    ].join(' · ');
    final body = term.parts.isEmpty ? term.description : term.intro;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppCard.inset,
        AppSpacing.xs,
        AppSpacing.xs,
        AppSpacing.s14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(term.label, style: AppTextStyles.feedBottleName),
                    Text(filedUnder, style: AppTextStyles.feedDay),
                  ],
                ),
              ),
              _RemoveMark(onPressed: onRemove, tooltip: '나의 용어 사전에서 빼기'),
            ],
          ),
          if (body != null && body.isNotEmpty) _TermText(body),
          for (final part in term.parts) ...<Widget>[
            const Padding(
              padding: EdgeInsets.only(
                top: AppSpacing.sm,
                right: AppSpacing.s10,
              ),
              child: Divider(height: 1, color: AppColors.borderSubtle),
            ),
            Row(
              key: ValueKey<String>('saved-term-part-${part.key}'),
              children: <Widget>[
                Expanded(
                  child: Text(
                    part.label,
                    style: AppTextStyles.body.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                _RemoveMark(
                  onPressed: onRemovePart(part),
                  tooltip: '${part.label} 설명 빼기',
                ),
              ],
            ),
            _TermText(part.description),
          ],
        ],
      ),
    );
  }
}

/// The filled bookmark that takes a term out.
class _RemoveMark extends StatelessWidget {
  const _RemoveMark({required this.onPressed, required this.tooltip});

  final VoidCallback? onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) => AppIconButton(
    onPressed: onPressed,
    tooltip: tooltip,
    size: AppIconButtonSize.compact,
    child: const SaveMark(saved: true, size: 22),
  );
}

class _TermText extends StatelessWidget {
  const _TermText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: AppSpacing.s10),
    child: KeptText(
      text,
      style: AppTextStyles.modalBody.copyWith(height: 22 / 14),
    ),
  );
}
