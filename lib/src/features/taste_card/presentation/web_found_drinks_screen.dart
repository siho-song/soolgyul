import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/format/korean_particles.dart';
import '../../../design/app_tokens.dart';
import '../../../design/start_flow_tokens.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/gyeol_looking.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_top_bar.dart';
import '../../catalog/data/catalog_search_gateway.dart';
import '../../taste_fit/data/taste_fit_gateway.dart';
import 'web_bottle_search.dart';
import '../data/visitor_ranking.dart';
import 'widgets/found_drinks_parts.dart';
import 'widgets/keep_result_sheet.dart';

/// What the web says while a visitor's record is judged.
const findingDrinksLine = '맞는 술을 찾고 있어요';

/// On the web, the three bottles that fit the visitor's one record best, by
/// price band, and the button that keeps the record in the app: its sheet
/// says what the app gives and opens it ([onOpenApp]). A visitor back from
/// the store, whose app can open the card at once, meets a shorter one with
/// [onReopenApp].
class WebFoundDrinksScreen extends StatefulWidget {
  const WebFoundDrinksScreen({
    required this.ranking,
    required this.drinkName,
    required this.onOpenApp,
    this.onReopenApp,
    this.catalog,
    this.search,
    this.buildDetail,
    this.onSheetOpened,
    this.closeSheetOnOpen = false,
    super.key,
  });

  final VisitorRanking ranking;
  final CatalogSearchGateway? catalog;
  final VisitorSearchAsk? search;
  final Widget Function(FitListRowView)? buildDetail;

  /// The bottle the visitor recorded.
  final String drinkName;
  final VoidCallback onOpenApp;
  final VoidCallback? onReopenApp;

  /// Called when the visitor asks to see the app sheet.
  final VoidCallback? onSheetOpened;

  /// Whether the sheet closes as the app is opened: on an iPhone, which
  /// comes back to this page from the store.
  final bool closeSheetOnOpen;

  @override
  State<WebFoundDrinksScreen> createState() => _WebFoundDrinksScreenState();
}

class _WebFoundDrinksScreenState extends State<WebFoundDrinksScreen> {
  bool _exposed = false;
  bool _withSearch = false;
  bool _searching = false;
  bool _detail = false;
  FitListRowView? _result;

  Future<void> _expose() async {
    if (!mounted || widget.search == null || _exposed) return;
    _exposed = true;
    try {
      final state = await widget.search!('expose');
      if (!mounted) return;
      setState(() {
        _withSearch = state.withSearch;
        _result = state.result;
      });
    } on Object {
      // Leave the ranking and its store link usable during a network outage.
      _exposed = false;
    }
  }

  Future<void> _count(String action) async {
    try {
      await widget.search!(action);
    } on Object {
      // A missing count must not delay the clipboard or the app link.
    }
  }

  void _search() {
    if (_result == null) {
      unawaited(_count('open'));
      setState(() => _searching = true);
      return;
    }
    unawaited(_count('repeat'));
    widget.onSheetOpened?.call();
    unawaited(_openSheet(repeat: true));
  }

  void _back() => setState(() {
    _searching = false;
    _detail = false;
  });

  late final AppLifecycleListener _lifecycle;
  bool _sheetOpen = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _welcomeBack);
    WidgetsBinding.instance.addPostFrameCallback((_) => _welcomeBack());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Back from the store: the way into the installed app comes up by itself.
  void _welcomeBack() {
    if (mounted && widget.onReopenApp != null) unawaited(_openSheet());
  }

  Future<void> _openSheet({bool repeat = false}) async {
    if (_sheetOpen) return;
    _sheetOpen = true;
    await showKeepResultSheet(
      context,
      repeat: repeat,
      onOpenApp: () {
        if (repeat) unawaited(_count('repeat_click'));
        widget.onOpenApp();
      },
      onReopenApp: widget.onReopenApp,
      closeOnOpen: widget.closeSheetOnOpen,
    );
    _sheetOpen = false;
  }

  void _keepRecord() {
    widget.onSheetOpened?.call();
    unawaited(_openSheet());
  }

  Widget _footer(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
    child: AppButton(
      key: const ValueKey<String>('keep-record-button'),
      label: label,
      size: AppButtonSize.sheet,
      onPressed: _keepRecord,
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_searching || _detail) {
      return PopScope<Object?>(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _back();
        },
        child: _searching
            ? WebBottleSearch(
                kind: widget.ranking.ownKind,
                catalog: widget.catalog!,
                ask: widget.search!,
                onBack: _back,
                onResult: (row) => setState(() {
                  _result = row;
                  _searching = false;
                  _detail = true;
                }),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTopBar.back(onPressed: _back, title: '내 입맛과 얼마나 맞을까?'),
                  Expanded(child: widget.buildDetail!(_result!)),
                  _footer('앱에서 다른 술도 찾아보기'),
                ],
              ),
      );
    }
    return ListenableBuilder(
      listenable: widget.ranking,
      builder: (context, _) {
        final ranking = widget.ranking;
        if (!ranking.settled) {
          return const GyeolLooking(message: findingDrinksLine);
        }
        if (!_exposed &&
            ranking.rows?.isNotEmpty == true &&
            widget.catalog != null &&
            widget.buildDetail != null) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => unawaited(_expose()),
          );
        }
        final name = widget.drinkName;
        final kind = ranking.ownKind.label;
        final compact = MediaQuery.sizeOf(context).height < 730;
        final title = '내 입맛에 맞는 $kind TOP 3';
        final popular = '인기 $kind${endsOnConsonant(kind) ? '을' : '를'}';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (compact)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 16, 14, 6),
                        child: Column(
                          children: [
                            Text(title, style: StartFlow.title),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              '가격대별 $popular 내 입맛 순으로 골랐어요.',
                              style: StartFlow.note,
                            ),
                          ],
                        ),
                      )
                    else
                      FoundDrinksHeading(
                        title: title,
                        line:
                            '$name${endsOnConsonant(name) ? '을' : '를'} 기준으로 $popular\n내 입맛에 맞는 순서로 골랐어요.',
                      ),
                    const SizedBox(height: AppSpacing.xs),
                    if (ranking.bands.isNotEmpty)
                      FoundPriceBands(ranking: ranking),
                    const SizedBox(height: AppSpacing.md),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: FoundDrinksCard(
                        ranking: ranking,
                        places: 3,
                        faces: true,
                      ),
                    ),
                    if (_withSearch) _searchEntry(kind, compact),
                  ],
                ),
              ),
            ),
            _footer('앱에서 계속 찾아보기'),
          ],
        );
      },
    );
  }

  Widget _searchEntry(String kind, bool compact) {
    final again = _result != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, compact ? 14 : 26, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!again) ...[
            Text(
              '따로 궁금한 $kind${endsOnConsonant(kind) ? '이' : '가'} 있나요?',
              style: StartFlow.statusTitle,
            ),
            SizedBox(height: compact ? 8 : 12),
          ],
          Material(
            color: AppColors.surfaceCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.compactCard),
              side: const BorderSide(
                color: AppColors.actionPrimary,
                width: 1.2,
              ),
            ),
            child: InkWell(
              onTap: _search,
              borderRadius: BorderRadius.circular(AppRadii.compactCard),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 15,
                ),
                child: Row(
                  children: [
                    const AppIcon(
                      AppIconAsset.search,
                      color: AppColors.actionPrimary,
                      size: 22,
                    ),
                    const SizedBox(width: AppSpacing.s10),
                    Expanded(
                      child: Text(
                        again ? '다른 $kind 검색하기' : '$kind 이름이나 브랜드 검색',
                        style: StartFlow.lead.copyWith(
                          fontWeight: again ? FontWeight.w700 : null,
                          color: again
                              ? AppColors.actionPrimary
                              : AppColors.textTertiary,
                        ),
                      ),
                    ),
                    const AppIcon(
                      AppIconAsset.next,
                      size: 18,
                      color: AppColors.actionPrimary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (again) ...[
            SizedBox(height: compact ? 2 : 8),
            AppButton(
              variant: AppButtonVariant.tertiary,
              size: AppButtonSize.popup,
              label: '방금 확인한 술 다시 보기',
              onPressed: () => setState(() => _detail = true),
            ),
          ],
        ],
      ),
    );
  }
}
