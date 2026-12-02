import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_section_action.dart';
import '../../../../widgets/app_state_view.dart';
import '../../../../widgets/app_surface.dart';
import '../../data/fit_judgments.dart';
import '../fit_judgments_screens.dart';

/// 최근 스캔한 술 on the home: the last few camera or album scans, each
/// opening its list again, and 더보기 to all of them. A list read with none
/// in it keeps the title and says there is none yet, without 더보기; until
/// the first answer the section is not there at all. A list that did not
/// load says so under the title, with the retry, under what it showed
/// before.
class FitJudgmentsSection extends StatefulWidget {
  const FitJudgmentsSection({
    required this.log,
    required this.onOpen,
    required this.onMore,
    super.key,
  });

  final FitJudgmentLog log;
  final ValueChanged<FitJudgment> onOpen;
  final VoidCallback onMore;

  /// How many the home shows.
  static const int shown = 3;

  @override
  State<FitJudgmentsSection> createState() => _FitJudgmentsSectionState();
}

class _FitJudgmentsSectionState extends State<FitJudgmentsSection> {
  List<FitJudgment> _judgments = const <FitJudgment>[];

  /// A list has been read once, so an empty [_judgments] means there is none.
  bool _loaded = false;
  Object? _loadError;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    widget.log.changes.addListener(_reload);
    unawaited(_load());
  }

  @override
  void didUpdateWidget(FitJudgmentsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.log != widget.log) {
      oldWidget.log.changes.removeListener(_reload);
      widget.log.changes.addListener(_reload);
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    widget.log.changes.removeListener(_reload);
    super.dispose();
  }

  void _reload() => unawaited(_load());

  /// A list that fails to load leaves what was shown.
  Future<void> _load() async {
    final request = ++_request;
    try {
      final page = await widget.log.gateway.judgments(
        limit: FitJudgmentsSection.shown,
      );
      if (mounted && request == _request) {
        setState(() {
          _judgments = page.judgments;
          _loaded = true;
          _loadError = null;
        });
      }
    } catch (error) {
      if (mounted && request == _request) {
        setState(() => _loadError = error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final failure = _loadError;
    if (!_loaded && failure == null) return const SizedBox.shrink();
    final none = _judgments.isEmpty && failure == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const AppSectionRule(),
        AppSection(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      fitJudgmentsTitle,
                      style: AppTextStyles.sectionTitle,
                    ),
                  ),
                  if (!none)
                    AppSectionAction(
                      key: const ValueKey<String>('home-judgments-more'),
                      label: fitJudgmentsMoreLabel,
                      onPressed: widget.onMore,
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (none)
                const AppEmptyView(
                  key: ValueKey<String>('home-judgments-none'),
                  message: fitJudgmentsHomeEmpty,
                ),
              if (failure != null) ...<Widget>[
                AppCardError(
                  key: const ValueKey<String>('home-judgments-failed'),
                  message: fitJudgmentsLoadFailed,
                  error: failure,
                  onRetry: _reload,
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              for (final (index, judgment) in _judgments.indexed) ...<Widget>[
                if (index > 0)
                  const Divider(height: 1, color: AppColors.borderSubtle),
                FitJudgmentRow(
                  judgment: judgment,
                  onTap: () => widget.onOpen(judgment),
                  trailing: fitJudgmentChevron,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
