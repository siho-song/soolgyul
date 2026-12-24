import 'dart:async';

import 'package:characters/characters.dart';
import 'package:flutter/foundation.dart';

import '../../../core/contract/api.g.dart' show ApiFailure;
import '../../../design/app_tokens.dart';
import 'account_completion_gateway.dart';
import 'nickname_rule.dart';
import 'profile_preferences_gateway.dart';

/// What a member is told whose nickname someone else already has.
const nicknameTakenNotice = '다른 분이 먼저 쓰고 있어요';

/// Whether [nickname] is free; the member's own current name counts as free.
typedef NicknameChecker = Future<bool> Function(String nickname);

/// Whether a save was refused for a nickname someone else has: the sign-up
/// call's code, or the rename call's error.
bool isNicknameTaken(Object? error) => switch (error) {
  AccountCompletionException(:final code) => code == _takenCode,
  ProfilePreferencesException(:final cause) =>
    cause is ApiFailure && cause.code == _takenCode,
  _ => false,
};

const _takenCode = 'display_name_taken';

/// Whether a rename was refused because the last one was less than a month
/// ago.
bool isNicknameChangeTooSoon(Object? error) =>
    error is ProfilePreferencesException &&
    error.cause is ApiFailure &&
    (error.cause! as ApiFailure).code == _tooSoonCode;

const _tooSoonCode = 'display_name_change_too_soon';

/// Which names are known to be taken: asked of the server a moment after the
/// typing stops (only names the field's own rules let through), and told by a
/// save that was refused. A name is compared without case and outer spaces.
class NicknameTakenCheck {
  NicknameTakenCheck({required this.check, required this.onChanged});

  /// Null asks nothing; only a refused save marks a name.
  final NicknameChecker? check;
  final VoidCallback onChanged;

  static const wait = AppDurations.slow;

  final _taken = <String>{};
  Timer? _timer;

  static String _same(String name) => name.trim().toLowerCase();

  bool isTaken(String name) => _taken.contains(_same(name));

  void markTaken(String name) {
    if (_taken.add(_same(name))) onChanged();
  }

  /// A name the server can be asked about: whole letters, two to twelve.
  static bool askable(String name) {
    final length = name.characters.length;
    return length >= 2 &&
        length <= 12 &&
        nicknamePattern.hasMatch(name) &&
        !name.contains(nicknameLooseJamo);
  }

  /// The field changed to [name]: asks once the typing has stopped.
  void typed(String name) {
    _timer?.cancel();
    final ask = check;
    final trimmed = name.trim();
    if (ask == null || !askable(trimmed) || isTaken(trimmed)) return;
    _timer = Timer(wait, () async {
      try {
        if (!await ask(trimmed)) markTaken(trimmed);
      } catch (_) {
        // Unanswered, the name is taken as free; saving says if it is not.
      }
    });
  }

  void dispose() => _timer?.cancel();
}
