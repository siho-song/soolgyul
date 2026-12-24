import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_layout.dart';
import '../../../../design/social_tokens.dart';
import '../../../../widgets/app_network_image.dart';
import '../../../../widgets/app_paper.dart';
import '../../../../widgets/app_snack_bar.dart';
import '../../../../widgets/app_top_bar.dart';
import '../../data/friends_words.dart';
import '../../data/share_gateway.dart';
import '../widgets/social_ui.dart';
import 'share_card_view.dart';

/// 지인에게 추천하기, a page pushed over the app: the card as it will be sent
/// (touching it switches its colour through `card.tones`), the colour dots, a
/// field for the sender's own words (shown live in the card's middle) and,
/// below them, 카카오톡으로 공유, all on one scrolling page (nothing pinned).
/// The back button closes it. [onSend] gets the
/// card as composed: the words as its quote (null for none) and the picked
/// tone.
/// [card] is read for the preview, a quiet frame standing in meanwhile;
/// when it cannot be read the page closes again and [onUnavailable] says
/// so. [onSend] sends the card and tells whether it went; the page closes
/// when it did and says so when not.
Future<void> openShareComposer(
  BuildContext context, {
  required Future<ShareCard> card,
  required Future<bool> Function(ShareCard card) onSend,
  VoidCallback? onUnavailable,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    builder: (_) => _ShareComposer(
      card: card,
      onSend: onSend,
      onUnavailable: onUnavailable,
    ),
  ),
);

class _ShareComposer extends StatefulWidget {
  const _ShareComposer({
    required this.card,
    required this.onSend,
    required this.onUnavailable,
  });

  final Future<ShareCard> card;
  final Future<bool> Function(ShareCard card) onSend;
  final VoidCallback? onUnavailable;

  @override
  State<_ShareComposer> createState() => _ShareComposerState();
}

class _ShareComposerState extends State<_ShareComposer> {
  final _words = TextEditingController();
  ShareCard? _card;
  String _tone = '';
  bool _sending = false;

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  List<String> get _tones {
    final card = _card!;
    return card.tones.isEmpty ? <String>[card.tone] : card.tones;
  }

  void _nextTone() {
    final tones = _tones;
    final next = (tones.indexOf(_tone) + 1) % tones.length;
    setState(() => _tone = tones[next]);
  }

  /// [card] as the sender composed it, the picture of what is sent.
  ShareCard _composed(ShareCard card) {
    final words = _words.text.trim();
    return ShareCard(
      recordId: card.recordId,
      drinkId: card.drinkId,
      name: card.name,
      photoUrl: card.photoUrl,
      line: card.line,
      place: card.place,
      quote: words.isEmpty ? null : words,
      details: card.details,
      tone: _tone,
      tones: card.tones,
      rating: card.rating,
      revisit: card.revisit,
    );
  }

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  /// The longest the card waits for its photo before it shows without it.
  static const _photoWait = Duration(seconds: 2);

  /// Fetches the bottle's photo first, so the card shows with it rather than
  /// the photo coming in after; a slow or failing photo does not hold the
  /// card past [_photoWait].
  Future<void> _fetchPhoto(ShareCard card) async {
    final url = card.photoUrl;
    if (url == null || url.isEmpty) return;
    await precacheImage(
      networkImageProvider(url),
      context,
      onError: (_, _) {},
    ).timeout(_photoWait, onTimeout: () {});
  }

  Future<void> _read() async {
    try {
      final card = await widget.card;
      if (!mounted) return;
      await _fetchPhoto(card);
      if (!mounted) return;
      setState(() {
        _card = card;
        _tone = card.tone;
        // The server's first draft fills the words, the sender's to keep,
        // change or clear; the hint shows only once they are cleared.
        final draft = card.draft;
        if (draft != null && _words.text.isEmpty) _words.text = draft;
      });
    } catch (_) {
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onUnavailable?.call();
    }
  }

  Future<void> _send() async {
    final card = _card;
    if (card == null || _sending) return;
    setState(() => _sending = true);
    final sent = await widget.onSend(_composed(card));
    if (!mounted) return;
    if (sent) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _sending = false);
    showAppSnackBar(context, ShareWords.sendFailed);
  }

  @override
  Widget build(BuildContext context) {
    final card = _card;
    return AppPaperScaffold(
      appBar: AppTopBar.back(
        title: ShareWords.composerTitle,
        onPressed: () => Navigator.of(context).pop(),
      ),
      body: SafeArea(
        top: false,
        // One scrolling page, the button last: nothing is pinned, so over the
        // keyboard the member scrolls to the card or the button.
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.symmetric(
            horizontal: AppLayout.contentHorizontalPadding,
            vertical: AppSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 300),
                  child: card == null
                      ? const _CardPlaceholder()
                      : GestureDetector(
                          key: const ValueKey<String>('share-card-tap'),
                          behavior: HitTestBehavior.opaque,
                          onTap: _nextTone,
                          child: ShareCardView(
                            _composed(card),
                            editor: _words,
                            hint: ShareWords.messageHint,
                          ),
                        ),
                ),
              ),
              if (card != null) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                _ToneDots(
                  tones: _tones,
                  current: _tone,
                  onPick: (tone) => setState(() => _tone = tone),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              SocialButton(
                key: const ValueKey<String>('share-send'),
                label: ShareWords.kakao,
                loading: _sending,
                enabled: card != null,
                onPressed: _send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The card's colours as dots to choose from, a ring around the one it
/// wears.
class _ToneDots extends StatelessWidget {
  const _ToneDots({
    required this.tones,
    required this.current,
    required this.onPick,
  });

  final List<String> tones;
  final String current;
  final ValueChanged<String> onPick;

  Widget _dot(String tone) {
    final dot = DecoratedBox(
      decoration: BoxDecoration(
        color: ShareCardView.toneOf(tone),
        shape: BoxShape.circle,
      ),
    );
    final key = ValueKey<String>('share-tone-dot-$tone');
    if (tone != current) {
      return SizedBox.square(
        key: key,
        dimension: SocialLayout.toneDot,
        child: dot,
      );
    }
    return Container(
      key: key,
      width: SocialLayout.toneRing,
      height: SocialLayout.toneRing,
      padding: const EdgeInsets.all(
        (SocialLayout.toneRing - SocialLayout.toneDot) / 2 -
            SocialLayout.toneRingEdge,
      ),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.actionPrimary,
          width: SocialLayout.toneRingEdge,
        ),
      ),
      child: dot,
    );
  }

  @override
  Widget build(BuildContext context) => Row(
    key: const ValueKey<String>('share-tone-dots'),
    mainAxisAlignment: MainAxisAlignment.center,
    children: <Widget>[
      for (final (index, tone) in tones.indexed)
        Semantics(
          button: true,
          selected: tone == current,
          label: '카드 색 ${index + 1}',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onPick(tone),
            child: SizedBox(
              width: SocialLayout.toneCell,
              height: AppSizes.minimumTapTarget,
              child: Center(child: _dot(tone)),
            ),
          ),
        ),
    ],
  );
}

/// The card's place while it is read: its size, in the page's muted tone.
class _CardPlaceholder extends StatelessWidget {
  const _CardPlaceholder();

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1 / ShareCardView.heightRatio,
    child: DecoratedBox(
      key: const ValueKey<String>('share-card-loading'),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
    ),
  );
}
