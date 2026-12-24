import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/format/korean_particles.dart';
import '../../../design/app_tokens.dart';
import '../../../design/start_flow_tokens.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/gyeol_looking.dart';
import '../../../widgets/kept_text.dart';
import '../data/visitor_ranking.dart';
import 'found_drinks_screen.dart';
import 'widgets/found_drinks_parts.dart';
import 'widgets/keep_result_sheet.dart';

/// What the web says while a visitor's record is judged.
const findingDrinksLine = '맞는 술을 찾고 있어요';

/// On the web, the five bottles that fit the visitor's one record best, by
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
    this.onSheetOpened,
    this.closeSheetOnOpen = false,
    super.key,
  });

  final VisitorRanking ranking;

  /// The bottle the visitor recorded.
  final String drinkName;
  final VoidCallback onOpenApp;
  final VoidCallback? onReopenApp;

  /// Told each time 기록 저장하기 opens its sheet, to count it.
  final VoidCallback? onSheetOpened;

  /// Whether the sheet closes as the app is opened: on an iPhone, which
  /// comes back to this page from the store.
  final bool closeSheetOnOpen;

  @override
  State<WebFoundDrinksScreen> createState() => _WebFoundDrinksScreenState();
}

class _WebFoundDrinksScreenState extends State<WebFoundDrinksScreen> {
  static const _places = 5;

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

  Future<void> _openSheet() async {
    if (_sheetOpen) return;
    _sheetOpen = true;
    await showKeepResultSheet(
      context,
      onOpenApp: widget.onOpenApp,
      onReopenApp: widget.onReopenApp,
      closeOnOpen: widget.closeSheetOnOpen,
    );
    _sheetOpen = false;
  }

  void _keepRecord() {
    widget.onSheetOpened?.call();
    unawaited(_openSheet());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.ranking,
    builder: (context, _) {
      final ranking = widget.ranking;
      if (!ranking.settled) {
        return const GyeolLooking(message: findingDrinksLine);
      }
      final name = widget.drinkName;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  FoundDrinksHeading(
                    title:
                        '내 입에 맞는 '
                        '${FoundDrinksScreen.object(ranking.kind)} 찾았어요!',
                    line:
                        '방금 기록한 $name${endsOnConsonant(name) ? '을' : '를'} '
                        '기준으로 골랐어요',
                  ),
                  if (ranking.bands.isNotEmpty)
                    FoundPriceBands(ranking: ranking),
                  const SizedBox(height: AppSpacing.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.socialX,
                    ),
                    child: FoundDrinksCard(
                      ranking: ranking,
                      places: _places,
                      faces: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.socialX,
              AppSpacing.md,
              AppSpacing.socialX,
              AppSpacing.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const KeptText(
                  '기록을 저장하면 훨씬 더 많은 술을 찾아 드릴게요',
                  textAlign: TextAlign.center,
                  style: StartFlow.note,
                ),
                const SizedBox(height: AppSpacing.md),
                AppButton(
                  key: const ValueKey<String>('keep-record-button'),
                  label: '기록 저장하기',
                  size: AppButtonSize.sheet,
                  onPressed: _keepRecord,
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}
