import 'package:flutter/services.dart';

/// A nickname: Korean, Latin letters and digits, with nothing between them.
final nicknamePattern = RegExp(r'^[0-9A-Za-z가-힣ㄱ-ㅎㅏ-ㅣ]+$');

/// The dots the 천지인 keyboard writes on the way to a vowel: ㆍ ᆞ ᆢ · ‥.
const _vowelDots = 'ㆍᆞᆢ·‥';

/// Whether [name] holds a dot of a vowel still being typed.
final nicknameBeingTyped = RegExp('[$_vowelDots]');

/// A Hangul consonant or vowel standing on its own (ㄱ, ㅏ and the rest of
/// the compatibility block): a name is saved only in whole letters. The
/// field still lets them in, as typing a letter goes through them.
final nicknameLooseJamo = RegExp('[\u3131-\u318E]');

/// What a member is told who saves a name with a letter left loose.
const nicknameLooseJamoNotice = '한글은 완성된 글자로 입력해 주세요.';

/// What a member is told whose name is under two letters, where 다음 stays
/// off for it.
const nicknameTooShortNotice = '닉네임은 2글자 이상 입력해 주세요.';

/// What a nickname field lets in, typed or pasted: a nickname's letters and
/// the vowel dots. Dropping the dots would stop the vowel from being typed
/// at all; a name that still holds one is refused by [nicknamePattern] when
/// it is saved.
final nicknameInput = FilteringTextInputFormatter.allow(
  RegExp('[0-9A-Za-z가-힣ㄱ-ㅎㅏ-ㅣ$_vowelDots]'),
);
