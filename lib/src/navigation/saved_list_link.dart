import 'package:flutter/widgets.dart';

import 'app_route.dart';
import 'app_router.dart';

/// The action of a notice that something was saved: it opens the list it
/// was saved to.
const String savedListOpenLabel = '이동';

/// What opens the saved list [route] from [context]: null outside the app's
/// router, or when the list is already open beneath, where going back
/// reaches it.
VoidCallback? openSavedListFrom(BuildContext context, AppRoute route) {
  final router = AppRouterScope.maybeOf(context);
  if (router == null || router.stack.contains(route)) return null;
  return () => router.push(route);
}
