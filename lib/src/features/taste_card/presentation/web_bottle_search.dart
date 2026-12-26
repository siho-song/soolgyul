import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/catalog/drink_type.dart';
import '../../../core/format/korean_particles.dart';
import '../../../design/app_tokens.dart';
import '../../../design/start_flow_tokens.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_text_field.dart';
import '../../../widgets/app_top_bar.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../catalog/data/catalog_search_gateway.dart';
import '../../recording/presentation/widgets/drink_search_results.dart';
import '../../taste_fit/data/catalog_search_session.dart';
import '../../taste_fit/data/taste_fit_gateway.dart';

/// Editing the query or switching bottles does not use the visitor's one fit.
class WebBottleSearch extends StatefulWidget {
  const WebBottleSearch({
    required this.kind,
    required this.catalog,
    required this.ask,
    required this.onResult,
    required this.onBack,
    super.key,
  });
  final DrinkType kind;
  final CatalogSearchGateway catalog;
  final VisitorSearchAsk ask;
  final ValueChanged<FitListRowView> onResult;
  final VoidCallback onBack;

  @override
  State<WebBottleSearch> createState() => _WebBottleSearchState();
}

class _WebBottleSearchState extends State<WebBottleSearch> {
  late final CatalogSearchSession _session = CatalogSearchSession(
    () => widget.catalog,
    kind: () => widget.kind,
  );
  String _term = '';
  DrinkSelection? _selected;
  bool _judging = false;
  bool _failed = false;
  List<CatalogDrink>? _popular;
  bool _popularFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_suggest());
  }

  Future<void> _suggest() async {
    try {
      final drinks = await widget.catalog.suggestedDrinks(
        forEveryone: true,
        kind: widget.kind,
      );
      if (mounted) setState(() => _popular = drinks);
    } on Object {
      if (mounted) setState(() => _popularFailed = true);
    }
  }

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final selected = _selected;
    if (selected == null || _judging) return;
    setState(() {
      _judging = true;
      _failed = false;
    });
    try {
      final state = await widget.ask(
        'judge',
        drinkId: selected.catalogDrink.id,
      );
      if (!mounted) return;
      if (state.result case final result?) {
        widget.onResult(result);
        return;
      }
    } on Object {
      // The server can replay a completed judgment if the response was lost.
    }
    if (mounted) {
      setState(() {
        _judging = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind.label;
    final subject = '$kind${endsOnConsonant(kind) ? '이' : '가'}';
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return AbsorbPointer(
      absorbing: _judging,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTopBar.back(onPressed: widget.onBack, title: '$kind 검색'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!typing) ...[
                  Text('어떤 $subject 궁금하세요?', style: StartFlow.title),
                  const SizedBox(height: AppSpacing.s6),
                  const Text(
                    '한 병을 골라 내 입맛에 맞을지 확인해 보세요.',
                    style: StartFlow.note,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                ],
                AppTextField(
                  key: const ValueKey('visitor-query'),
                  variant: AppTextFieldVariant.searchPill,
                  autofocus: true,
                  hintText: '$kind 이름이나 브랜드 검색',
                  onChanged: (value) {
                    setState(() {
                      _term = value.trim();
                      _selected = null;
                      _failed = false;
                    });
                    _session.search(_term);
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: _session,
              builder: (context, _) {
                final initial = _term.isEmpty;
                if (initial ? _popularFailed : _session.failed) {
                  return Center(
                    child: TextButton(
                      onPressed: () {
                        if (initial) {
                          setState(() => _popularFailed = false);
                          unawaited(_suggest());
                        } else {
                          unawaited(_session.retry());
                        }
                      },
                      child: const Text('다시 시도'),
                    ),
                  );
                }
                if (initial ? _popular == null : _session.searching) {
                  return const Center(child: AppLoadingView(compact: true));
                }
                final drinks = (initial ? _popular! : _session.matches)
                    .where(
                      (d) =>
                          (DrinkType.fromKey(d.categoryKey) ??
                              d.category.type) ==
                          widget.kind,
                    )
                    .map(DrinkSelection.catalogMatch)
                    .toList();
                if (drinks.isEmpty) {
                  return Center(
                    child: Text(
                      initial
                          ? '$kind 이름을 검색해 보세요.'
                          : '검색한 $subject 없어요. 다른 이름으로 찾아보세요.',
                      style: StartFlow.note,
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                      child: Text(
                        initial
                            ? '인기 $kind'
                            : '$kind 검색 결과 ${drinks.length}${_session.hasMore ? '+' : ''}개',
                        style: StartFlow.statusTitle,
                      ),
                    ),
                    Expanded(
                      child: DrinkSearchResults(
                        scrollable: true,
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                        drinks: drinks,
                        selectedDrink: _selected,
                        onDrinkSelected: (selection) {
                          FocusScope.of(context).unfocus();
                          setState(() {
                            _selected = selection;
                            _failed = false;
                          });
                        },
                        onEndReached: initial
                            ? null
                            : () => unawaited(_session.loadMore(_term)),
                        loadingMore: _session.loadingMore,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          if (_failed)
            const Text(
              '분석을 불러오지 못했어요. 다시 시도해 주세요.',
              style: StartFlow.note,
              textAlign: TextAlign.center,
            ),
          if (!typing || _selected != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
              child: AppButton(
                label: '내 입맛에 맞는지 확인하기',
                onPressed: _selected == null ? null : _confirm,
                isDisabled: _selected == null,
                isLoading: _judging,
                size: AppButtonSize.sheet,
              ),
            ),
        ],
      ),
    );
  }
}
