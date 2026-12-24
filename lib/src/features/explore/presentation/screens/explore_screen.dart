import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/social_tokens.dart';
import '../../../../widgets/app_page_scroll_view.dart';
import '../../../../widgets/main_tab_title.dart';
import '../../../editorial/data/editorial_article_gateway.dart';
import '../../../friends/presentation/widgets/social_ui.dart';
import '../../../editorial/data/editorial_article.dart';
import '../../data/explore_tag.dart';
import '../widgets/explore_feed_widgets.dart';
import '../../../../widgets/app_state_view.dart';
import '../../../../widgets/app_snack_bar.dart';
import '../../../../core/kept_first.dart';

/// The feed tab's 매거진: a row of drink hashtags, then every post (or the
/// posts of the chosen tag) as their covers in two columns, newest first.
/// Without the feed's parts it is the whole tab.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({
    required this.onOpenArticle,
    this.gateway,
    this.firstTag,
    this.header,
    super.key,
  });

  /// Stands where the tab's title '피드' would: the feed's two parts (친구,
  /// 매거진) where the tab has them.
  final Widget? header;

  final ValueChanged<EditorialArticle> onOpenArticle;

  /// The chip chosen when the tab first opens: the member's 관심 주종 when
  /// they chose just one; `null` starts on 전체. The tab stays built for
  /// the session, so the reader's own choice stays after that.
  final ExploreTag? firstTag;

  /// `null` shows an empty feed (previews and tests).
  final EditorialArticleGateway? gateway;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  late ExploreTag? _tag = widget.firstTag;
  List<EditorialArticle>? _articles;
  Object? _loadError;

  /// A cover was tapped and its post is being asked after.
  bool _opening = false;
  static const _checkWait = Duration(seconds: 2);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final gateway = widget.gateway;
    if (gateway == null) {
      setState(() => _articles = const <EditorialArticle>[]);
      return;
    }
    setState(() {
      _articles = null;
      _loadError = null;
    });
    // What the phone kept from last time shows until the server answers,
    // and in place of its failure when that comes first.
    if (gateway case final KeepsLast<List<EditorialArticle>> keeper) {
      unawaited(
        keeper.kept().then((kept) {
          if (mounted && kept != null && _articles == null) {
            setState(() {
              _articles = kept;
              _loadError = null;
            });
          }
        }, onError: (Object _) {}),
      );
    }
    try {
      final articles = await gateway.fetchPublishedArticles();
      if (!mounted) return;
      setState(() => _articles = articles);
    } catch (error) {
      if (!mounted) return;
      // The kept posts stay readable when the server cannot be reached.
      if (_articles == null) setState(() => _loadError = error);
    }
  }

  /// Pulled down: the posts on screen stay until the new ones arrive, and
  /// stay if they do not. The server is asked now, past a list the gateway
  /// read a while ago and still keeps.
  Future<void> _refresh() async {
    final gateway = widget.gateway;
    if (gateway == null || _articles == null) return _load();
    try {
      final articles = await switch (gateway) {
        final RereadsPublishedArticles source =>
          source.rereadPublishedArticles(),
        _ => gateway.fetchPublishedArticles(),
      };
      if (!mounted) return;
      setState(() => _articles = articles);
    } catch (error) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        failureLine(error, '이야기를 새로 불러오지 못했어요. 잠시 후 다시 시도해 주세요.'),
      );
    }
  }

  /// The list may have been read a while ago: a post is asked after before
  /// it opens, and one withdrawn since leaves the list instead. Without an
  /// answer in time it opens, as the kept posts do offline.
  Future<void> _open(EditorialArticle article) async {
    if (_opening) return;
    final checker = switch (widget.gateway) {
      final ChecksPublishedArticle checker => checker,
      _ => null,
    };
    if (checker == null) return widget.onOpenArticle(article);
    _opening = true;
    bool published;
    try {
      published = await checker.isPublished(article.id).timeout(_checkWait);
    } catch (_) {
      published = true;
    } finally {
      _opening = false;
    }
    if (!mounted) return;
    if (published) return widget.onOpenArticle(article);
    setState(
      () => _articles = <EditorialArticle>[
        for (final kept in _articles ?? const <EditorialArticle>[])
          if (kept.id != article.id) kept,
      ],
    );
    showAppSnackBar(context, '내려간 이야기라 열 수 없어요.');
  }

  /// 전체 clears the tag, and so does tapping the chosen tag again.
  void _selectTag(ExploreTag? tag) =>
      setState(() => _tag = _tag == tag ? null : tag);

  List<EditorialArticle> get _visible => <EditorialArticle>[
    for (final article in _articles ?? const <EditorialArticle>[])
      if (_tag?.matches(article) ?? true) article,
  ];

  /// The covers, or what stands in their place while there are none.
  Widget _feed(List<EditorialArticle> visible) {
    if (_loadError != null) {
      return SocialErrorView(
        title: '이야기를 불러오지 못했어요',
        error: _loadError,
        onRetry: _load,
      );
    }
    if (_articles == null) return const AppLoadingView();
    if (visible.isEmpty) {
      return SocialEmptyView(
        message: _tag == null ? '아직 등록된 이야기가 없어요.' : '선택한 주종에 등록된 이야기가 없어요.',
      );
    }
    return ExploreArticleGrid(
      articles: visible,
      onOpen: (article) => unawaited(_open(article)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;

    // The tag row runs edge to edge, as over 나의 용어 사전; the rest keeps
    // the gutter.
    return AppPageScrollView(
      topPadding: AppSpacing.lg,
      onRefresh: _refresh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppContentPadding(
            horizontalPadding: SocialLayout.pageX,
            child: widget.header ?? const MainTabTitle('피드'),
          ),
          ExploreTagRow(selected: _tag, onSelected: _selectTag),
          const SizedBox(height: AppSpacing.s14),
          AppContentPadding(
            horizontalPadding: SocialLayout.pageX,
            child: _feed(visible),
          ),
        ],
      ),
    );
  }
}
