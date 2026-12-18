import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_page_indicator.dart';
import '../data/friends_example_note.dart';
import '../data/friends_words.dart';
import 'friend_note_card.dart';
import 'share_card/share_card_view.dart';

/// What the 친구 part shows a member with no friend yet: slides that move on
/// by themselves like the app's first screen, each a title, a line and a
/// picture (a friend's note with its reactions; the card a drink is
/// recommended with), the dots under them. The way in is the header's 친구
/// chip.
class FriendsOnboarding extends StatefulWidget {
  const FriendsOnboarding({super.key});

  /// How long a slide stays before the next one comes by itself.
  static const slideInterval = Duration(seconds: 4);

  @override
  State<FriendsOnboarding> createState() => _FriendsOnboardingState();
}

class _FriendsOnboardingState extends State<FriendsOnboarding> {
  final _pages = PageController();
  Timer? _next;
  int _page = 0;

  static const _slides = <Widget>[_ExampleNote(), _ExampleCard()];

  /// The same pictures without their keys, laid out unseen for the height.
  static const _measured = <Widget>[
    _ExampleNote(keyed: false),
    _ExampleCard(keyed: false),
  ];

  @override
  void initState() {
    super.initState();
    _wait();
  }

  @override
  void dispose() {
    _next?.cancel();
    _pages.dispose();
    super.dispose();
  }

  /// Starts the wait for the next slide again: after a swipe or a touch too.
  void _wait() {
    _next?.cancel();
    _next = Timer(FriendsOnboarding.slideInterval, _showNext);
  }

  void _showNext() {
    if (!mounted || !_pages.hasClients) return;
    unawaited(
      _pages.animateToPage(
        (_page + 1) % _slides.length,
        duration: AppDurations.slow,
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey<String>('friends-onboarding'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      // As tall as the tallest slide: each is laid out unseen, and the
      // pages lie over them.
      Stack(
        children: <Widget>[
          for (final (index, slide) in _measured.indexed)
            Visibility(
              visible: false,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: _Slide(index: index, child: slide),
            ),
          Positioned.fill(
            child: Listener(
              onPointerDown: (_) => _wait(),
              child: PageView(
                key: const ValueKey<String>('friends-onboarding-slides'),
                controller: _pages,
                onPageChanged: (page) {
                  setState(() => _page = page);
                  _wait();
                },
                children: <Widget>[
                  for (final (index, slide) in _slides.indexed)
                    _Slide(index: index, fill: true, child: slide),
                ],
              ),
            ),
          ),
          // The dots at the foot, in the room under the example's day, so
          // they stay on the first screen.
          Positioned(
            left: 0,
            right: 0,
            bottom: AppSpacing.sm,
            child: IgnorePointer(
              child: AppPageIndicator(
                count: _slides.length,
                activeIndex: _page,
              ),
            ),
          ),
        ],
      ),
    ],
  );
}

/// One slide: its title and line over the picture.
class _Slide extends StatelessWidget {
  const _Slide({required this.index, required this.child, this.fill = false});

  final int index;
  final Widget child;

  /// On a page as tall as the tallest slide: a shorter picture sits in the
  /// middle of the room under the words rather than at its top.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final (title, body) = FriendsWords.onboardSlides[index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
      children: <Widget>[
        Text(
          title,
          textAlign: TextAlign.center,
          style: AppTextStyles.onboardingTitle,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          body,
          textAlign: TextAlign.center,
          style: AppTextStyles.onboardingBody,
        ),
        const SizedBox(height: AppSpacing.lg),
        if (fill) Expanded(child: Center(child: child)) else child,
      ],
    );
  }
}

/// A made-up friend's note from last night, drawn by the feed's own card but
/// only to look at, a bubble saying who gave one reaction.
class _ExampleNote extends StatelessWidget {
  const _ExampleNote({this.keyed = true});

  final bool keyed;

  @override
  Widget build(BuildContext context) => Column(
    key: keyed ? const ValueKey<String>('friends-example-note') : null,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      FriendNoteCard.example(
        note: friendsExampleNote,
        dayLabel: friendsExampleDay,
        hint: friendsExampleHint,
      ),
    ],
  );
}

/// The recommendation card of the same bottle, drawn by the share card itself.
class _ExampleCard extends StatelessWidget {
  const _ExampleCard({this.keyed = true});

  final bool keyed;

  @override
  Widget build(BuildContext context) => Column(
    key: keyed ? const ValueKey<String>('friends-example-card') : null,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: const ShareCardView(
            friendsExampleShareCard,
            photo: AssetImage(friendsExamplePhoto),
          ),
        ),
      ),
    ],
  );
}
