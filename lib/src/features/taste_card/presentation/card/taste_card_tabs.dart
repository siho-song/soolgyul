part of '../taste_card_screen.dart';

// 한잔 카드 | 테이스팅 노트: the two tabs over a card that carries a note. A card without one has no tabs and is drawn
// as it always was.

enum _CardTab {
  card('한잔 카드', 'taste-card-tab-card'),
  note('테이스팅 노트', 'taste-card-tab-note');

  const _CardTab(this.label, this.key);

  final String label;
  final String key;
}

/// The two names side by side at the page's left, staying put while either
/// tab scrolls under them: the chosen one in bold ink, the other in grey.
class _CardTabBar extends StatelessWidget {
  const _CardTabBar({required this.selected, required this.onSelect});

  final _CardTab selected;
  final ValueChanged<_CardTab> onSelect;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      _NoteLayout.side,
      AppSpacing.s6,
      _NoteLayout.side,
      0,
    ),
    child: Row(
      children: <Widget>[
        for (final tab in _CardTab.values) ...<Widget>[
          if (tab.index > 0) const SizedBox(width: AppSpacing.lg),
          Flexible(
            child: _CardTabLabel(
              tab: tab,
              selected: tab == selected,
              onTap: () => onSelect(tab),
            ),
          ),
        ],
      ],
    ),
  );
}

class _CardTabLabel extends StatelessWidget {
  const _CardTabLabel({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final _CardTab tab;
  final bool selected;
  final VoidCallback onTap;

  static final _other = NoteSheetText.tab.copyWith(
    fontWeight: FontWeight.w600,
    color: NoteSheetText.quiet,
  );

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: GestureDetector(
      key: ValueKey<String>(tab.key),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        height: AppSizes.minimumTapTarget,
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          child: Text(
            tab.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: selected ? NoteSheetText.tab : _other,
          ),
        ),
      ),
    ),
  );
}

/// One tab's page. Both tabs stay alive so each keeps its place, and the
/// route's scroll controller, which a tap on the iOS status bar scrolls to
/// the top, goes to the tab on screen alone; the other holds one of its own
/// meanwhile.
class _TabPage extends StatefulWidget {
  const _TabPage({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_TabPage> createState() => _TabPageState();
}

class _TabPageState extends State<_TabPage> {
  final _idle = ScrollController();

  @override
  void dispose() {
    _idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final route = PrimaryScrollController.maybeOf(context);
    return PrimaryScrollController(
      controller: widget.active && route != null ? route : _idle,
      child: widget.child,
    );
  }
}

/// The 한잔 카드 tab while the card is written again from the answers
/// corrected on the note.
class _CardRewriting extends StatelessWidget {
  const _CardRewriting();

  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey<String>('taste-card-rewriting'),
    padding: const EdgeInsets.symmetric(horizontal: 28),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(bottom: 28),
            child: CircularProgressIndicator(color: _TasteCardColors.wine),
          ),
          KeptText(
            '수정한 내용으로\n한잔 카드를 다시 쓰고 있어요',
            textAlign: TextAlign.center,
            style: _TasteCardText.headline,
          ),
        ],
      ),
    ),
  );
}

/// Over the screen while leaving it waits for the card to be written
/// again, or the note's form for what it opens with: a small spinner, and
/// nothing under it takes a tap.
class _LeaveHeld extends StatelessWidget {
  const _LeaveHeld();

  @override
  Widget build(BuildContext context) => const AbsorbPointer(
    key: ValueKey<String>('taste-card-leave-held'),
    child: Center(
      child: SizedBox.square(
        dimension: AppSizes.iconLg,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: _TasteCardColors.wine,
        ),
      ),
    ),
  );
}

/// Asks, when leaving found the corrected answers could not be sent,
/// whether to try again (true) or to leave without them (false).
class _RewriteFailedDialog extends StatelessWidget {
  const _RewriteFailedDialog({this.error});

  /// What the write failed with: a connection failure is told as one.
  final Object? error;

  @override
  Widget build(BuildContext context) {
    final words = failureWords(error, title: '고친 답을 반영하지 못했어요.');
    return AppDialogBody(
      title: words.title,
      body: words.description,
      actions: _actions(context),
    );
  }

  List<Widget> _actions(BuildContext context) => <Widget>[
    AppButton(
      key: const ValueKey<String>('taste-card-rewrite-leave'),
      label: '나가기',
      variant: AppButtonVariant.neutral,
      size: AppButtonSize.popup,
      onPressed: () => Navigator.of(context).pop(false),
    ),
    AppButton(
      key: const ValueKey<String>('taste-card-rewrite-retry'),
      label: '다시 시도',
      size: AppButtonSize.popup,
      onPressed: () => Navigator.of(context).pop(true),
    ),
  ];
}
