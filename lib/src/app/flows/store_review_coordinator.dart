import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/errors/error_report.dart';
import '../../features/store_review/data/store_review.dart';
import 'app_gateways.dart';
import 'flow_host.dart';

/// Asks for a store review when the member comes back from a bottle's fit
/// that showed its verdict: the app has just done what it is for. Without
/// [AppGateways.storeReview] nobody is asked.
class StoreReviewCoordinator {
  StoreReviewCoordinator(
    this._host,
    this._gateways, {
    required this.pagesSettled,
    this.now = DateTime.now,
  });

  final FlowHost _host;
  final AppGateways _gateways;
  final DateTime Function() now;

  /// Completes once no page is still moving away.
  final Future<void> Function() pagesSettled;
  bool _busy = false;

  /// A page takes well under a second to move away.
  static const _longestWait = Duration(seconds: 3);

  /// Counts the fit just left and asks when the member may be asked.
  /// [mayAsk] is false when another question was just put to the member.
  Future<void> fitLeft({required bool mayAsk}) async {
    final review = _gateways.storeReview;
    if (_busy || review == null || _gateways.isWeb) return;
    _busy = true;
    try {
      final at = now();
      final record = await review.countFit(at);
      if (!mayAsk || !mayAskForStoreReview(record: record, now: at)) return;
      final route = _host.router.currentRoute;
      await WidgetsBinding.instance.endOfFrame;
      await pagesSettled().timeout(_longestWait);
      if (!_host.mounted || _host.router.currentRoute != route) return;
      if (await review.request()) await review.rememberAsked(at);
    } on TimeoutException {
      // The page never came to rest: the next fit asks instead.
    } catch (error, stack) {
      reportError(error, stack, where: 'store review');
    } finally {
      _busy = false;
    }
  }
}
