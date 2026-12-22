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
/// opening its list again, and 더보기 to all of them. With no scan yet, and
/// until the first answer, the section is not there at all. A list that
/// did not load says so under the title, with the retry, under what it
/// showed before.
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
  /// What the home last read (warmed while the app loaded), shown at once
  /// and read again under it.
  late List<FitJudgment> _judgments =
      widget.log.latest ?? const <FitJudgment>[];

  /// A list has been read once, so an empty [_judgments] means there is none.
  late bool _loaded = widget.log.latest != null;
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
      final judgments = await widget.log.readLatest(FitJudgmentsSection.shown);
      if (mounted && request == _request) {
        setState(() {
          _judgments = judgments;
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
    if (failure == null && (!_loaded || _judgments.isEmpty)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xxl),
      child: AppSection(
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
                if (_judgments.isNotEmpty)
                  AppSectionAction(
                    key: const ValueKey<String>('home-judgments-more'),
                    label: fitJudgmentsMoreLabel,
                    onPressed: widget.onMore,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            if (failure != null) ...<Widget>[
              AppCardError(
                key: const ValueKey<String>('home-judgments-failed'),
                message: fitJudgmentsLoadFailed,
                error: failure,
                onRetry: _reload,
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            if (_judgments.isNotEmpty)
              Container(
                key: const ValueKey<String>('home-judgments-card'),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(AppRadii.compactCard),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: <Widget>[
                    for (final (index, judgment)
                        in _judgments.indexed) ...<Widget>[
                      if (index > 0)
                        const Divider(
                          height: 1,
                          thickness: 1,
                          color: AppColors.borderSubtle,
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        child: FitJudgmentRow(
                          judgment: judgment,
                          onTap: () => widget.onOpen(judgment),
                          trailing: fitJudgmentChevron,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
