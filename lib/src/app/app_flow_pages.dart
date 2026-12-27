part of 'app_flow.dart';

/// Route-to-screen wiring for [AppFlow]. Screens receive coordinator state
/// and callbacks; no flow logic lives here.
extension _AppFlowPages on _AppFlowState {
  Widget _buildRoutePage(BuildContext context, AppRoute route) =>
      _buildCurrentScreen(route);

  /// Every route renders inside one [AppScreen]: the header comes from
  /// [AppHeaderPolicy], the bottom navigation from [_activeTabOf] and the
  /// body from [_screenBody].
  Widget _buildCurrentScreen(AppRoute route) {
    final activeTab = _activeTabOf(route);
    return _appScreen(
      route: route,
      bottomNavigationBar: activeTab == null
          ? null
          : _bottomNavigation(activeTab),
      child: _screenBody(route),
    );
  }

  /// The tab highlighted in the bottom navigation, or `null` for routes
  /// shown without it.
  AppTab? _activeTabOf(AppRoute route) => switch (route) {
    AppRoute.home => AppTab.home,
    AppRoute.preference => AppTab.preference,
    AppRoute.explore => AppTab.explore,
    AppRoute.profile => AppTab.profile,
    _ => null,
  };

  /// The body of each route. One exhaustive switch, grouped by section, so
  /// a new route without a screen fails to compile.
  Widget _screenBody(AppRoute route) => switch (route) {
    // App entry
    AppRoute.appLoading => const AppLoadingScreen(),
    AppRoute.appLogin => OnboardingLoginScreen(
      onLogin: _account.signIn,
      webCard: switch (_claim.preview) {
        final result? => WebCardPreview(card: result.viewData),
        null => null,
      },
      busy: _account.enteringApp,
    ),
    // Onboarding
    AppRoute.onboardingWelcome => _welcomeScreen(),
    AppRoute.onboardingSearch => _onboardingSearchScreen(),
    AppRoute.onboardingQuestions => _buildSensoryQuestionnaire(
      _SensoryContext.onboarding(_onboarding),
    ),
    AppRoute.onboardingResult => _buildTasteCardResult(),
    AppRoute.profileSetup => _stepsBackFirst(
      ProfileSetupScreen(
        step: _setupStep,
        profileDraft: _onboarding.state.profileSetupDraft,
        onProfileChanged: _account.updateProfileSetup,
        accountDraft: _onboarding.state.accountCompletionDraft,
        onAccountChanged: _account.updateAccountCompletion,
        onComplete: () => unawaited(_account.completeProfileSetup()),
        onOpenTerms: () => openLegalDocument(context, LegalDocument.terms),
        onOpenPrivacy: () => openLegalDocument(context, LegalDocument.privacy),
        submitting: _account.profileSetupSaving,
        saveError: _account.profileSetupSaveError,
        onCheckNickname: _account.nicknameAvailable,
      ),
    ),
    // Home
    AppRoute.home => HomeScreen(
      onOpenTasteFit: () => router.push(AppRoute.tasteFitSearch),
      onStartRecord: () => unawaited(_startRecord()),
      onOpenTaste: _gateways.myTaste == null
          ? null
          : () => router.push(AppRoute.myTaste),
      startingRecord: _startingRecord,
      // Reading photos is on-device; the web has no reader. The list a
      // photo makes is kept on the account.
      onScanCamera: _scanCamera,
      onFindInPhoto: switch ((_gateways.catalogSearch, _fitJudgments)) {
        (final catalog?, final log?) when !kIsWeb => () => unawaited(
          _openPhotoDrinks(catalog, log, PhotoList.cart),
        ),
        _ => null,
      },
      fitJudgments: switch (_fitJudgments) {
        final log? => FitJudgmentsSection(
          log: log,
          onOpen: _openFitJudgment,
          onMore: () => router.push(AppRoute.fitJudgments),
        ),
        null => null,
      },
      lineups: switch (_gateways.tasteFit) {
        final gateway? => HomeLineupsSection(
          gateway: gateway,
          onOpen: (lineup) => unawaited(
            openFitLineup(
              _overPages,
              lineup: lineup,
              gateway: gateway,
              onSelect: _openTasteFitDetail,
            ),
          ),
        ),
        null => null,
      },
      onRefresh: _reloadRecords,
    ),
    AppRoute.tasteFitSearch => TasteFitSearchScreen(
      catalogSearchGateway: _gateways.catalogSearch,
      tasteFitGateway: _gateways.tasteFit,
      discoveryEvents: _gateways.discoveryEvents,
      suggestions: SuggestedDrinksFor.member(_account.gender),
      // The member's 관심 주종 lead the chips; the first is chosen.
      drinkKinds: drinkKindsInterestsFirst(_account.interests),
      revision: _recordsRevision,
      onSelect: _openTasteFitDetail,
      onTakePhoto: _scanCamera,
      onBack: back,
    ),
    AppRoute.myTaste => switch (_gateways.myTaste) {
      final gateway? => MyTasteScreen(
        gateway: gateway,
        nickname: _account.nickname,
        revision: _recordsRevision,
        onStartRecord: () => unawaited(_startRecord()),
        startingRecord: _startingRecord,
      ),
      null => const SizedBox.shrink(),
    },
    AppRoute.fitJudgments => switch (_fitJudgments) {
      final log? => FitJudgmentsScreen(
        log: log,
        editing: _judgmentsEditing,
        onOpen: _openFitJudgment,
        onScan: _scanCamera,
      ),
      null => const SizedBox.shrink(),
    },
    AppRoute.tasteFitDetail => switch (_tasteFit) {
      final selection? => TasteFitDetailScreen(
        key: ValueKey<String>(selection.drink.id),
        selection: selection,
        gateway: _gateways.tasteFit,
        revision: _recordsRevision,
        saveButton: _tasteFitSaveButton(),
        onRecord: widget.isWeb
            ? null
            : () => _record.startWith(selection.drink),
        onJudged: (verdict, noCardsNote) => refresh(
          () => _tasteFit = (
            drink: selection.drink,
            verdict: verdict,
            noCardsNote: noCardsNote,
            judged: true,
          ),
        ),
      ),
      null => const Center(
        child: Text('검색창에서 술을 골라 보세요.', style: AppTextStyles.modalBody),
      ),
    },
    // Preference
    AppRoute.preference => PreferenceHistoryScreen(
      onOpenCard: (resultId) => unawaited(_tasteCard.open(resultId)),
      onOpenSearch: () => router.push(AppRoute.historySearch),
      onRefresh: _reloadRecords,
    ),
    AppRoute.historySearch => HistorySearchScreen(
      onBack: back,
      onOpenCard: (resultId) => unawaited(_tasteCard.open(resultId)),
      // A record starts over home, where 기록하기 is.
      onStartRecord: () {
        router.replaceRoot(AppRoute.home);
        unawaited(_startRecord());
      },
    ),
    // Explore
    AppRoute.explore => switch (_gateways.friends) {
      final friends? => FeedScreen(
        magazine: _magazine,
        friends: FriendsTab(
          gateway: friends,
          revision: _social.revision,
          onOpenDrink: _social.openDrink,
        ),
        onAddFriend: () => unawaited(_social.addFriend()),
        onRefresh: _social.reread,
        unread: _social.unread,
        onOpenNotices: () => unawaited(_social.openNotices()),
        onShown: () => unawaited(_social.refreshUnread()),
      ),
      // Without friends the tab is its articles alone.
      null => _magazine(null),
    },
    AppRoute.editorialArticle => switch (_selectedEditorialArticle) {
      final article? => EditorialArticleDetailScreen(article: article),
      null => const Center(
        child: Text('피드에서 읽고 싶은 글을 골라 보세요.', style: AppTextStyles.modalBody),
      ),
    },
    // Profile
    AppRoute.profile => ProfileScreen(
      nickname: _account.nickname,
      photoUrl: _myPhotoUrl,
      onLoadPhoto: () => unawaited(_loadMyPhoto()),
      interests: _account.interests,
      onNavigate: _openProfileDestination,
      onSaveInterests: _account.saveProfileInterests,
      onLoadProfile: _account.hydrateProfilePreferences,
    ),
    AppRoute.savedDrinks => SavedDrinksScreen(
      gateway: _gateways.tasteFit,
      savedDrinks: _gateways.savedDrinks,
      onFindDrinks: () => router.push(AppRoute.tasteFitSearch),
      revision: _savedDrinksRevision,
      recordsRevision: _recordsRevision,
      // The fit page asks for the verdict itself.
      onOpen: (drink) => _openTasteFitDetail((
        drink: drink,
        verdict: null,
        noCardsNote: null,
        judged: false,
      )),
    ),
    AppRoute.savedTerms => const SavedTermsScreen(),
    AppRoute.profileEdit => switch (_gateways.friends) {
      final friends? => ProfileEditScreen(
        gateway: friends,
        nickname: _account.nickname,
        onSaveNickname: _account.saveNickname,
        onCheckNickname: _account.nicknameAvailable,
        nicknameChangeableAt: _account.nicknameChangeableAt,
        photoUrl: _myPhotoUrl,
        onPhotoChanged: (url) => refresh(() => _myPhotoUrl = url),
      ),
      null => const SizedBox.shrink(),
    },
    AppRoute.supportInquiry => SupportInquiryScreen(
      gateway: _gateways.supportInquiry,
      kept: _keptInquiry,
    ),
    AppRoute.policy => PolicyScreen(
      onSignOut: _account.signOut,
      onRequestAccountDeletion: _gateways.accountDeletion == null
          ? null
          : _account.requestAccountDeletion,
      marketingConsentGateway: _gateways.marketingConsent,
      notificationAccess: _gateways.isWeb ? null : _gateways.notifications,
      notificationPromptMemory: _gateways.notificationPromptMemory,
      isActive: _route == AppRoute.policy,
    ),
    // Recording
    AppRoute.recordSearch => _drinkSearchScreen(
      initialDrinkName: _record.state.drinkSelection?.displayName,
      onDrinkSelection: _record.continueWithDrinkSelection,
      suggestions: SuggestedDrinksFor.member(_account.gender),
      initialKind: DrinkType.fromKey(
        _record.state.drinkSelection?.catalogDrink.categoryKey,
      ),
      // Label reading is on-device; the web has no recognizer.
      labelTextRecognizer: kIsWeb ? null : const PlatformLabelTextRecognizer(),
    ),
    AppRoute.recordQuestions => _buildSensoryQuestionnaire(
      _SensoryContext.record(_record),
    ),
  };

  Widget _welcomeScreen() {
    if (!widget.isWeb && _claim.hasPending) {
      return WebCardWelcomeScreen(
        onOpen: () => unawaited(_claim.openForVisitor()),
      );
    }
    // Look the suggested drinks up while the visitor reads the welcome page
    // so the search page shows them as soon as it opens.
    unawaited(_suggestedToVisitor());
    return OnboardingWelcomeScreen(
      onStart: () {
        if (widget.isWeb) _gateways.analytics.event('web_start_tap');
        _onboarding.startFlow();
      },
      onLogin: widget.isWeb ? null : _openMemberLogin,
      busy: !widget.isWeb && _account.enteringApp,
      // A card the visitor made within the day opens again from here.
      onReopenCard: _onboarding.hasVisitorCard
          ? _onboarding.reopenVisitorCard
          : null,
    );
  }

  Future<List<CatalogDrink>> _suggestedToVisitor() =>
      switch (_gateways.catalogSearch) {
        final catalog? => SuggestedDrinks.load(
          catalog,
          const SuggestedDrinksFor.everyone(),
        ),
        null => Future.value(const <CatalogDrink>[]),
      };

  /// While a web visitor reads the welcome page: a question asked of a server
  /// that may have slept, and the search page's photos one after another, so
  /// that they stand in their rows as it opens.
  Future<void> _readySearchForVisitor() async {
    final suggested = await _suggestedToVisitor();
    if (!mounted || suggested.isEmpty) return;
    _questionsAhead.ask(DrinkSelection.catalogMatch(suggested.first));
    for (final photo in suggested.map((drink) => drink.photoUrl).nonNulls) {
      if (!mounted) return;
      await precacheImage(
        DrinkResultPhoto.imageFor(
          photo,
          pixelRatio: MediaQuery.devicePixelRatioOf(context),
        ),
        context,
        onError: (_, _) {},
      );
    }
  }

  /// 이미 계정이 있어요: the login over the first page, counted as the login
  /// screen is.
  void _openMemberLogin() {
    _gateways.analytics.screen(AppRoute.appLogin.name);
    unawaited(showMemberLoginSheet(_overPages, onLogin: _account.signIn));
  }

  Widget _onboardingSearchScreen() => _drinkSearchScreen(
    initialDrinkName: _onboarding.state.entryDraft.drinkName,
    onDrinkSelection: _onboarding.continueWithDrinkSelection,
    // Onboarding shows one list whoever opens it.
    suggestions: const SuggestedDrinksFor.everyone(),
    initialKind: DrinkType.fromKey(
      _onboarding.state.entryDraft.drinkSelection?.catalogDrink.categoryKey,
    ),
    // The visitor's one bottle is what the ranking is judged by.
    title: '기준이 될 술을 골라 주세요',
  );

  /// The first record and every record after it open the same search page.
  Widget _drinkSearchScreen({
    required String? initialDrinkName,
    required ValueChanged<DrinkSelection> onDrinkSelection,
    required SuggestedDrinksFor suggestions,
    LabelTextRecognizer? labelTextRecognizer,
    DrinkType? initialKind,
    String title = '기록하실 술을 골라 주세요',
  }) => RecordDrinkSearchScreen(
    // The member's 관심 주종 lead the chips; a visitor's start on 와인.
    drinkKinds: drinkKindsInterestsFirst(_account.interests),
    initialKind: initialKind,
    initialDrinkName: initialDrinkName,
    labelTextRecognizer: labelTextRecognizer,
    pickLabelPhoto: _gateways.labelPhotoPicker,
    catalogSearchGateway: _gateways.catalogSearch,
    discoveryEvents: _gateways.discoveryEvents,
    title: title,
    searchHintText: '술 이름이나 브랜드 검색',
    onDrinkSelection: onDrinkSelection,
    onDrinkConfirming: _questionsAhead.ask,
    suggestions: suggestions,
  );

  Widget _buildTasteCardResult() {
    final state = _tasteCard.state;
    final result = state.result;
    if (state.phase == TasteCardFlowPhase.finalResult && result != null) {
      if (widget.isWeb) return _webFoundDrinks(result);
      final first = !result.isSaved && _visitorInApp;
      if ((!first || _firstCardOpen) && _claim.isWebCard(result)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              _route == AppRoute.onboardingResult &&
              identical(_tasteCard.state.result, result) &&
              (!first || _firstCardOpen)) {
            _claim.cardDisplayed(result);
          }
        });
      }
      if (first) return _firstResult(result);
      return TasteCardScreen(
        viewData: result.viewData,
        recordPrice: _shownRecordPrice(),
        noteEntries: _shownNoteEntries(),
        recordMemo: _shownRecordMemo(),
        answers: _shownAnswers(),
        noteOpener: _shownNoteOpener(),
        keptNote: switch (_shownOwnRecordId()) {
          final recordId? => _keptNoteFor(recordId),
          null => null,
        },
        // The first card just made offers its note's form once, where it
        // can be written; the tour has already spoken of it.
        offerNoteForm:
            !_tasteCard.showsSavedCard &&
            _tasteCard.viewContext == TasteCardViewContext.firstOnboarding &&
            !_tour.sawNote &&
            _shownNoteOpener() != null,
      );
    }
    final loadState = switch (state.phase) {
      TasteCardFlowPhase.submitting => TasteCardLoadState.loading,
      TasteCardFlowPhase.retryable => TasteCardLoadState.retryable,
      TasteCardFlowPhase.visitorLimit => TasteCardLoadState.visitorLimit,
      TasteCardFlowPhase.deleted => TasteCardLoadState.deleted,
      TasteCardFlowPhase.claimTaken => TasteCardLoadState.claimTaken,
      TasteCardFlowPhase.claimExpired => TasteCardLoadState.claimExpired,
      TasteCardFlowPhase.idle ||
      TasteCardFlowPhase.failure ||
      TasteCardFlowPhase.finalResult => TasteCardLoadState.failure,
    };
    return TasteCardStatusScreen(
      state: loadState,
      retryAt: state.visitorRetryAt,
      onRetry: () => unawaited(_tasteCard.retry()),
      // Past the visitor's limit the web hands over to the app as its card
      // does, and the app to its login.
      onOpenApp: widget.isWeb ? _openClaimLink : null,
      onLogin: () => router.push(AppRoute.appLogin),
      onBack: router.pop,
      // A web card that will not come into the app: back to where the
      // member was when its link opened.
      onClose: () {
        if (!router.pop()) router.replaceRoot(AppRoute.home);
      },
      savedCard: _tasteCard.showsSavedCard,
      makingLine: widget.isWeb
          ? findingDrinksLine
          : _claim.hasOpened
          ? _webResultLine
          : makingCardLine,
    );
  }

  /// A visitor's card on screen, kept by no account: on the web, or in the
  /// app before the login.
  TasteCardResult? _shownVisitorCard() {
    final state = _tasteCard.state;
    final result = state.result;
    return state.phase == TasteCardFlowPhase.finalResult &&
            result != null &&
            !result.isSaved &&
            (widget.isWeb || _visitorInApp)
        ? result
        : null;
  }

  Widget _webFoundDrinks(TasteCardResult result) {
    final iphone =
        defaultTargetPlatform == TargetPlatform.iOS &&
        result.pendingConversion != null;
    return WebFoundDrinksScreen(
      key: ValueKey<String>(result.resultId),
      ranking: _visitorRankingFor(result),
      drinkName: result.viewData.product.drinkNameSnapshot,
      buildDetail: TasteFitDetailScreen.visitor,
      catalog: _gateways.catalogSearch,
      search: switch ((
        _gateways.tasteFit,
        result.pendingConversion,
        widget.visitorKeep,
      )) {
        (final VisitorSearchGateway gateway, final ticket?, final keep?) =>
          (action, {drinkId}) => gateway.visitorSearch(
            resultId: ticket.resultId,
            sessionId: ticket.anonymousSessionId,
            ticket: ticket.conversionToken,
            withSearch: keep.withSearch,
            action: action,
            drinkId: drinkId,
          ),
        _ => null,
      },
      onOpenApp: _openClaimLink,
      onReopenApp: iphone && widget.visitorKeep?.openedApp == true
          ? () => _openClaimLink(reopen: true)
          : null,
      closeSheetOnOpen: iphone,
      onSheetOpened: () => _gateways.analytics.event('save_sheet_open'),
    );
  }

  /// What is said while a card brought from the web, and what it finds, are
  /// read.
  static const _webResultLine = '웹에서 받아온 결과를\n정리하고 있어요';

  /// A visitor's first record, made in the app or brought from the web: what
  /// it found, then its card, which the login keeps.
  Widget _firstResult(TasteCardResult result) => _stepsBackFirst(
    _firstCardOpen
        ? TasteCardScreen(
            viewData: result.viewData,
            onSaveCard: () => unawaited(
              showSaveCardLoginSheet(_overPages, onLogin: _account.signIn),
            ),
          )
        : ListenableBuilder(
            listenable: _visitorRankingFor(result),
            builder: (context, found) =>
                _claim.hasOpened && !_visitorRankingFor(result).settled
                ? const GyeolLooking(message: _webResultLine)
                : found!,
            child: FoundDrinksScreen(
              ranking: _visitorRankingFor(result),
              onOpenCard: () => refresh(() => _firstCardOpen = true),
            ),
          ),
  );

  /// A page the back swipe leaves only once its own steps are back at the
  /// first ([_stepBackWithin]).
  Widget _stepsBackFirst(Widget page) => ValueListenableBuilder(
    valueListenable: _setupStep,
    child: page,
    builder: (context, step, page) => PopScope<Object?>(
      canPop: _shownVisitorCard() == null && step == ProfileSetupStep.name,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _stepBackWithin();
      },
      child: page!,
    ),
  );

  /// What fits the visitor's record, asked with the card's conversion
  /// ticket; one ranking for a card, however often its page is built.
  VisitorRanking _visitorRankingFor(TasteCardResult result) {
    if (_visitorRanking case final ranking?
        when _rankedResultId == result.resultId) {
      return ranking;
    }
    final old = _visitorRanking;
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
    _rankedResultId = result.resultId;
    final ticket = result.pendingConversion;
    final gateway = _gateways.tasteFit;
    return _visitorRanking = VisitorRanking(
      ({kind, band}) async {
        if (ticket == null || gateway == null) {
          throw StateError('no ticket to rank with');
        }
        return gateway.visitorRanking(
          resultId: ticket.resultId,
          sessionId: ticket.anonymousSessionId,
          ticket: ticket.conversionToken,
          kind: kind,
          band: band,
        );
      },
      ownKind:
          DrinkType.fromKey(result.viewData.product.categoryKey) ??
          DrinkType.wine,
    );
  }

  /// The member's saved record on screen, which its owner may write on:
  /// its price, its 총평, its tasting note. A member's first card is one
  /// like every card after it, whichever pages asked its questions. A
  /// visitor's card, the web's, is kept by no account and is only read.
  String? _shownOwnRecordId() {
    final state = _tasteCard.state;
    final result = state.result;
    final recordId = result?.recordId;
    if (state.phase != TasteCardFlowPhase.finalResult ||
        result == null ||
        recordId == null ||
        !result.isSaved) {
      return null;
    }
    return recordId;
  }

  RecordPriceEditor? _shownRecordPrice() => switch (_shownOwnRecordId()) {
    final recordId? => _recordPriceFor(recordId),
    null => null,
  };

  RecordMemoEditor? _shownRecordMemo() => switch (_shownOwnRecordId()) {
    final recordId? => _recordMemoFor(recordId),
    null => null,
  };

  TastingNoteEditor? _shownNoteEntries() => switch (_shownOwnRecordId()) {
    final recordId? => _noteEntriesFor(recordId),
    null => null,
  };

  TasteCardNoteOpener? _shownNoteOpener() => switch (_shownOwnRecordId()) {
    final recordId? => _noteOpenerFor(recordId),
    null => null,
  };

  TasteCardAnswersEditor? _shownAnswers() =>
      switch ((_shownOwnRecordId(), _tasteCard.state.result)) {
        (final recordId?, final card?) => _answersFor(recordId, card),
        _ => null,
      };

  /// One ⋯ at the right end of a saved card's header, with 공개 범위, 수정
  /// and 삭제. 수정 turns the card to its 테이스팅 노트, written where
  /// it stands; 삭제 asks first. A visitor's card, kept by no account, has
  /// neither.
  List<Widget> _resultHeaderActions() {
    final state = _tasteCard.state;
    final result = state.result;
    final recordId = result?.recordId;
    if (state.phase != TasteCardFlowPhase.finalResult ||
        result == null ||
        recordId == null ||
        !result.isSaved) {
      return const <Widget>[];
    }
    final opener = _shownNoteOpener();
    final onDelete = widget.isWeb
        ? null
        : () => unawaited(_confirmRecordDelete());
    if (opener == null && onDelete == null) return const <Widget>[];
    final friends = widget.isWeb ? null : _gateways.friends;
    final actions = TasteCardHeaderActions(
      key: ValueKey<String>('record-actions:$recordId'),
      onEdit: opener == null ? null : () => opener.open(TasteCardNoteSlot.edit),
      onDelete: onDelete,
      onSharing: friends == null
          ? null
          : () => unawaited(_social.askVisibility(recordId)),
      onShare: widget.isWeb || !_share.available
          ? null
          : () => unawaited(_share.openShare(recordId)),
      readFavorite: widget.isWeb || !_share.available
          ? null
          : () => _share.isFavorite(recordId),
      onFavorite: widget.isWeb || !_share.available
          ? null
          : (favorite) =>
                _share.setFavorite(context, recordId, favorite: favorite),
    );
    if (opener == null) return <Widget>[actions];
    // While the note is written the icons give way to 완료.
    return <Widget>[
      ListenableBuilder(
        listenable: opener,
        builder: (context, _) => switch (opener) {
          // 완료 turns while the form is kept.
          TasteCardNoteOpener(editing: true, saving: true) =>
            const SizedBox.square(
              key: ValueKey<String>('taste-card-note-saving'),
              dimension: AppSizes.headerButton,
              child: Center(child: AppSmallSpinner(semanticsLabel: '저장하는 중')),
            ),
          TasteCardNoteOpener(editing: true) => AppTopBarTextAction(
            key: const ValueKey<String>('taste-card-note-done'),
            label: '완료',
            onPressed: () => unawaited(_noteDone(opener, recordId)),
          ),
          _ => actions,
        },
      ),
    ];
  }

  /// 완료 of the note: once it is kept, 공개 범위 opens.
  Future<void> _noteDone(TasteCardNoteOpener opener, String recordId) async {
    if (await opener.done() && mounted && !widget.isWeb) {
      await _social.askVisibility(recordId);
    }
  }

  /// What the app's X does on a finished card: back where a card opened
  /// again came from, home after a card just made. Null on the web, and
  /// while no card is shown.
  VoidCallback? _resultClose(VoidCallback back) {
    final state = _tasteCard.state;
    if (widget.isWeb ||
        state.phase != TasteCardFlowPhase.finalResult ||
        state.result == null) {
      return null;
    }
    return _tasteCard.showsSavedCard ? back : () => unawaited(_closeNewCard());
  }

  /// The X of a card just made: home, once the card on screen allows it to
  /// be left, as its back does (corrected answers are written into the card
  /// first, and one that cannot be written asks).
  Future<void> _closeNewCard() async {
    if (router.leaveGuard case final mayLeave?) {
      if (!await mayLeave()) return;
    }
    if (!mounted || _route != AppRoute.onboardingResult) return;
    _tasteCard.save();
  }

  /// The save button on a bottle's fit page, for a member.
  /// The 맞는 술 page's share icon, recommending the drink to a friend; only
  /// for a member in the app.
  List<Widget> _tasteFitDetailActions() {
    final selection = _tasteFit;
    if (selection == null || widget.isWeb || !_share.available) {
      return const <Widget>[];
    }
    return <Widget>[
      AppTopBarIconAction(
        key: const ValueKey<String>('fit-share'),
        icon: AppIconAsset.share,
        tooltip: ShareWords.shareTooltip,
        onPressed: () => unawaited(_share.openDrinkShare(selection.drink.id)),
      ),
    ];
  }

  Widget? _tasteFitSaveButton() {
    final savedDrinks = _gateways.savedDrinks;
    final selection = _tasteFit;
    if (savedDrinks == null || selection == null) return null;
    return TasteFitSaveButton(
      key: ValueKey<String>('fit-save:${selection.drink.id}'),
      drinkId: selection.drink.id,
      gateway: savedDrinks,
      onChanged: () => refresh(() => _savedDrinksRevision++),
    );
  }

  /// The web's result opens the card's claim link on the intro site: a
  /// phone with the app opens it in the app, one without it reaches the
  /// store with the ticket. Without a ticket (the design fixture, or a
  /// visitor past the day's cards, who has no new card) the link has
  /// nothing to carry and the store page opens as it is. On a computer
  /// the card's own page is shown as a code for a phone's camera instead
  /// ([TasteCardVisitorLink]). On an iPhone the link
  /// is also copied first: an App Store install carries nothing into the
  /// app, which reads the clipboard once on its first run (the phone asks
  /// the member to allow the paste).
  /// Reopening uses the original HTTPS link in the tap, without a paste.
  Future<void> _openClaimLink({bool reopen = false}) async {
    final ticket = _tasteCard.state.result?.pendingConversion;
    final link = ticket == null
        ? Uri.parse(
            AppConfig.claimLinkBaseUrl,
          ).replace(path: TasteCardClaimLink.path)
        : TasteCardClaimLink.build(AppConfig.claimLinkBaseUrl, ticket);
    _gateways.analytics.event('app_link_opened');
    // A computer cannot take the app: the card goes on to a phone by a code.
    if (ticket != null && !_onPhoneBrowser) {
      unawaited(
        showVisitorQrDialog(
          _overPages,
          TasteCardVisitorLink.build(_webOrigin, ticket),
        ),
      );
      return;
    }
    // The card can also open the app when no ranking is available.
    if (ticket != null && !reopen) {
      _gateways.analytics.event('web_store_tap');
      _claim.recordHandoff(ticket, arrived: false);
    }
    if (ticket != null &&
        !reopen &&
        defaultTargetPlatform == TargetPlatform.iOS) {
      if (widget.visitorKeep case final keep?) refresh(keep.markOpenedApp);
      var copied = false;
      try {
        await Clipboard.setData(ClipboardData(text: link.toString()));
        copied = true;
      } on Object {
        // A browser that refuses the clipboard still goes on to the store.
      }
      _gateways.analytics.event(
        copied ? 'web_ios_copy_ok' : 'web_ios_copy_failed',
      );
    }
    unawaited(
      openLink(
        link.toString(),
        mode: LaunchMode.platformDefault,
        webOnlyWindowName: '_self',
      ).then((opened) {
        if (!opened && mounted) showFeedback('앱을 열지 못했어요. 잠시 후 다시 시도해 주세요.');
      }),
    );
  }

  /// The web app's own address, the page's when it has one.
  String get _webOrigin =>
      Uri.base.isScheme('http') || Uri.base.isScheme('https')
      ? Uri.base.origin
      : AppConfig.webUrl;

  /// Whether the web page is open on a phone (or a tablet) rather than a
  /// computer.
  bool get _onPhoneBrowser => switch (defaultTargetPlatform) {
    TargetPlatform.iOS || TargetPlatform.android => true,
    _ => false,
  };

  Widget _buildSensoryQuestionnaire(_SensoryContext sensory) {
    final session = sensory.session;
    final existing = session.data;
    if (existing != null) {
      return _buildLoadedSensoryQuestionnaire(existing, sensory);
    }
    final selection = sensory.resolveSelection();
    final pending = session.load ??= _questionsAhead.take(selection)
      ..then<void>(
        (_) {},
        // The retry view below says nothing of why; the report does.
        onError: (Object error, StackTrace stack) =>
            reportError(error, stack, where: 'questionnaire'),
      );
    return FutureBuilder<SensoryQuestionnaireData>(
      future: pending,
      builder: (context, snapshot) {
        // The failure of the load before stays in the snapshot while the
        // next one runs: only a load that has ended is told as failed, so
        // 다시 시도 shows the wait, not the same failure standing still.
        final ended = snapshot.connectionState == ConnectionState.done;
        if (ended && snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.screenX),
              child: AppErrorView(
                key: const ValueKey('sensory-load-retry'),
                title: '질문을 불러오지 못했어요',
                error: snapshot.error,
                onRetry: () => refresh(() => session.load = null),
              ),
            ),
          );
        }
        if (!ended || !snapshot.hasData) {
          return const GyeolLooking(message: '질문을 불러오고 있어요');
        }
        return _buildLoadedSensoryQuestionnaire(snapshot.requireData, sensory);
      },
    );
  }

  Widget _buildLoadedSensoryQuestionnaire(
    SensoryQuestionnaireData data,
    _SensoryContext sensory,
  ) {
    final session = sensory.session;
    var flow = session.flow;
    // Answers taken up from the phone or a web visitor's browser go in.
    flow ??= session.startFlow(data);
    if (_route == sensory.questionsRoute &&
        flow.current == SensoryPage.complete) {
      // Browser history may return without invoking the in-app back action.
      flow.back();
    }
    _countSensoryPage(flow);
    final stepsBack = _canGoBackInSensoryFlow(sensory);
    return PopScope<Object?>(
      canPop: !stepsBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back();
      },
      // The page's own swipe is off while a question goes back to the one
      // before: on the iPhone the swipe does that instead.
      child: EdgeSwipeBack(
        enabled:
            stepsBack &&
            !kIsWeb &&
            Theme.of(context).platform == TargetPlatform.iOS,
        onBack: back,
        child: SensoryQuestionnaireScreen(
          flow: flow,
          registry: data.registry,
          aromaMenu: data.aromaMenu,
          kind: data.kind,
          skip: _sensorySkip,
          recordLook: SensoryRecordLook(
            choices: data.appearance,
            chosen: session.look,
            onChoose: (field, option) => option == null
                ? session.look.remove(field)
                : session.look[field] = option,
          ),
          onChanged: () {
            _tasteCard.noteSensoryAnswersChanged(session);
            _countSensoryPage(flow!);
            sensory.keep();
          },
          onComplete: () => unawaited(sensory.submit()),
        ),
      ),
    );
  }

  /// A questionnaire page reached for the first time counts as a screen of
  /// its own (`recordQuestions_palate`). The first page is the route's own
  /// count, and the finished questionnaire is counted as the card made.
  void _countSensoryPage(SensoryQuestionFlow flow) {
    if (!identical(flow, _countedFlow)) {
      _countedFlow = flow;
      _countedPages
        ..clear()
        ..add(flow.current);
      return;
    }
    if (_countedPages.add(flow.current) &&
        flow.current != SensoryPage.complete) {
      _gateways.analytics.screen('${_route.name}_${flow.current.name}');
    }
  }

  Widget _appScreen({
    required AppRoute route,
    required Widget child,
    Widget? bottomNavigationBar,
  }) {
    return AppScreen(
      appBar: AppHeaderPolicy.build(
        route: route,
        onBack: back,
        onEditorialInstagram: switch (_selectedEditorialArticle?.instagramUrl) {
          final url? when route == AppRoute.editorialArticle => () => unawaited(
            openLink(url).then((opened) {
              if (!opened && mounted) showFeedback('링크를 열지 못했어요.');
            }),
          ),
          _ => null,
        },
        sensorySkip: _sensorySkip,
        resultActions: route == AppRoute.onboardingResult
            ? _resultHeaderActions()
            : const <Widget>[],
        fitJudgmentsActions: route == AppRoute.fitJudgments
            ? <Widget>[FitJudgmentsDeleteChip(editing: _judgmentsEditing)]
            : const <Widget>[],
        tasteFitDetailActions: route == AppRoute.tasteFitDetail
            ? _tasteFitDetailActions()
            : const <Widget>[],
        resultShowsSavedCard: _tasteCard.showsSavedCard,
        resultOnClose: route == AppRoute.onboardingResult
            ? _resultClose(back)
            : null,
        // While the note is written the header leads back to it, read.
        resultEditBack: switch (_shownNoteOpener()) {
          final opener?
              when route == AppRoute.onboardingResult && opener.editing =>
            () => unawaited(opener.back()),
          _ => null,
        },
        // A new card that could not be made leads back to its questions.
        resultCanGoBack: _tasteCard.newCardFailed,
        loginCanGoBack:
            route == AppRoute.appLogin && router.stack.first != route,
        // A card being made, and what a visitor's record found, are pages
        // of their own.
        resultWithoutHeader:
            _tasteCard.isMakingCard || _shownVisitorCard() != null,
        setupProgress: ProfileSetupStepBar(step: _setupStep),
        // In the app the welcome page opens over home, where 기록하기 is;
        // on the web it is where the visit starts.
        welcomeCanGoBack: route == AppRoute.onboardingWelcome && router.canPop,
      ),
      bottomNavigationBar: bottomNavigationBar,
      child: child,
    );
  }

  Widget _bottomNavigation(AppTab activeTab) {
    return AppBottomNav(activeTab: activeTab, onTab: _handleBottomTab);
  }

  void _handleBottomTab(AppTab tab) {
    router.replaceRoot(switch (tab) {
      AppTab.home => AppRoute.home,
      AppTab.preference => AppRoute.preference,
      AppTab.explore => AppRoute.explore,
      AppTab.profile => AppRoute.profile,
    });
  }

  /// Where a screen opened over the pages goes: the app's navigator, which
  /// this flow builds under itself, so its own context has none above it.
  BuildContext get _overPages => router.navigatorKey.currentContext ?? context;

  /// Opens the label camera; `null` where there is none: reading photos
  /// is on-device, the web has no reader, and the list a photo makes is
  /// kept on the account.
  VoidCallback? get _scanCamera =>
      switch ((_gateways.catalogSearch, _fitJudgments)) {
        (final catalog?, final log?) when !kIsWeb => () => unawaited(
          _openScanCamera(catalog, log),
        ),
        _ => null,
      };

  /// 내게 맞는 술 찾기's name search, unless it is the page already under.
  void _openFitSearch() {
    if (_route != AppRoute.tasteFitSearch) router.push(AppRoute.tasteFitSearch);
  }

  /// The camera for a bottle's label or a menu, over home.
  Future<void> _openScanCamera(
    CatalogSearchGateway catalog,
    FitJudgmentLog log,
  ) => openScanCamera(
    _overPages,
    catalogSearchGateway: catalog,
    recognizer: const PlatformLabelTextRecognizer(),
    reader: const PlatformLabelTextRecognizer(),
    judgments: log,
    onSelect: _openTasteFitDetail,
    tasteFitGateway: _gateways.tasteFit,
    discoveryEvents: _gateways.discoveryEvents,
    onStartRecord: _onboarding.startFlow,
    analytics: _gateways.analytics,
  );

  /// A screenshot or a bottle's photo from the album, and the drinks it
  /// shows, over home.
  Future<void> _openPhotoDrinks(
    CatalogSearchGateway catalog,
    FitJudgmentLog log,
    PhotoList list,
  ) => openPhotoDrinksFlow(
    _overPages,
    list: list,
    catalogSearchGateway: catalog,
    reader: const PlatformLabelTextRecognizer(),
    bottleRecognizer: const PlatformLabelTextRecognizer(),
    judgments: log,
    pickPhotos: onePhotoEach(_gateways.labelPhotoPicker),
    onSelect: _openTasteFitDetail,
    tasteFitGateway: _gateways.tasteFit,
    discoveryEvents: _gateways.discoveryEvents,
    onStartRecord: _onboarding.startFlow,
    analytics: _gateways.analytics,
  );

  void _openTasteFitDetail(TasteFitSelection selection) {
    refresh(() => _tasteFit = selection);
    router.push(AppRoute.tasteFitDetail);
  }

  /// A judgment of 최근 스캔한 술, its list open again over the page.
  void _openFitJudgment(FitJudgment judgment) => unawaited(
    openFitJudgment(
      _overPages,
      judgment: judgment,
      log: _fitJudgments!,
      onSelect: _openTasteFitDetail,
      onRetake: _scanCamera,
      onSearch: _openFitSearch,
      // Only a member without a card is offered it: their first record.
      onStartRecord: _onboarding.startFlow,
    ),
  );

  /// The feed's articles, under the feed's header where the tab has one.
  Widget _magazine(Widget? header) => ExploreScreen(
    gateway: _gateways.editorialArticle,
    // A member who chose one 관심 주종 starts on its chip.
    firstTag: _account.interests.length == 1 ? _account.interests.single : null,
    header: header,
    onOpenArticle: _openEditorialArticle,
  );

  void _openEditorialArticle(EditorialArticle article) {
    refresh(() => _selectedEditorialArticle = article);
    router.push(AppRoute.editorialArticle);
  }

  /// Reads the member's own photo for 내 정보; a failed read keeps what was
  /// shown.
  Future<void> _loadMyPhoto() async {
    final friends = _gateways.friends;
    if (friends == null) return;
    try {
      final url = await friends.myPhoto();
      if (mounted && url != _myPhotoUrl) refresh(() => _myPhotoUrl = url);
    } catch (_) {}
  }

  void _openProfileDestination(ProfileDestination destination) {
    if (destination == ProfileDestination.notice) {
      unawaited(openLegalDocument(context, LegalDocument.notice));
      return;
    }
    if (destination == ProfileDestination.friends) {
      unawaited(_social.openFriendsManage());
      return;
    }
    if (destination == ProfileDestination.myFeed) {
      unawaited(_social.openMyFeed());
      return;
    }
    if (destination == ProfileDestination.favoriteDrinks) {
      unawaited(_share.openFavorites());
      return;
    }
    router.push(switch (destination) {
      ProfileDestination.savedDrinks => AppRoute.savedDrinks,
      ProfileDestination.savedTerms => AppRoute.savedTerms,
      ProfileDestination.inquiry => AppRoute.supportInquiry,
      ProfileDestination.policy => AppRoute.policy,
      ProfileDestination.edit => AppRoute.profileEdit,
      ProfileDestination.notice => throw StateError('opened in the browser'),
      ProfileDestination.friends ||
      ProfileDestination.myFeed ||
      ProfileDestination.favoriteDrinks => throw StateError(
        'opened over the pages',
      ),
    });
  }
}
