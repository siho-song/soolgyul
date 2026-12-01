import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/kept_draft.dart';

import '../support/memory_saved_views.dart';

/// Holds each write until [release] lets it land.
class _SlowPhone extends MemorySavedViews {
  final writes = <Object?>[];
  final _gates = <Completer<void>>[];

  @override
  Future<void> write(String name, Object? json, {int? keepNewest}) async {
    writes.add(json);
    final gate = Completer<void>();
    _gates.add(gate);
    await gate.future;
    await super.write(name, json);
  }

  void release() {
    for (final gate in _gates) {
      if (!gate.isCompleted) gate.complete();
    }
  }
}

void main() {
  test('a draft is kept for the account and read back', () async {
    final phone = MemorySavedViews();
    final draft = KeptDraft(phone, 'inquiry_draft')
      ..keep(<String, Object?>{'content': '앱이 멈춰요'});

    expect(await draft.read(), <String, Object?>{'content': '앱이 멈춰요'});

    phone.account = 'member-b';
    expect(await draft.read(), isNull, reason: 'another account sees none');
  });

  test('changes made while a write is on its way are written after it, '
      'only the newest', () async {
    final phone = _SlowPhone();
    final draft = KeptDraft(phone, 'record_draft')..keep('first');
    await Future<void>.delayed(Duration.zero);
    draft
      ..keep('second')
      ..keep('third');
    phone.release();
    await Future<void>.delayed(Duration.zero);
    phone.release();

    expect(await draft.read(), 'third');
    expect(phone.writes, <Object?>['first', 'third']);
  });

  test('a draft forgotten after a change stays forgotten', () async {
    final phone = _SlowPhone();
    final draft = KeptDraft(phone, 'record_draft')..keep('answers');
    draft.forget();
    phone.release();

    expect(await draft.read(), isNull);
  });

  test('without a phone nothing is kept', () async {
    final draft = KeptDraft(null, 'record_draft')..keep('answers');
    expect(await draft.read(), isNull);
  });
}
