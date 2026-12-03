import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soolgyul/src/features/preferences/data/preference_history_content.dart';
import 'package:soolgyul/src/features/preferences/data/preference_history_providers.dart';

/// [child] under a fresh provider scope that reads through the given
/// gateways, as App hands them over; a failed read is not retried.
Widget withProviders({
  required Widget child,
  PreferenceHistoryGateway? history,
}) => ProviderScope(
  retry: (_, _) => null,
  overrides: [preferenceHistoryGatewayProvider.overrideWithValue(history)],
  child: child,
);
