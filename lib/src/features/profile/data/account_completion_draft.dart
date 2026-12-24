abstract final class AccountPolicyVersions {
  static const terms = 'soolgyul-terms-v1';
  static const privacy = 'soolgyul-privacy-v1';
  static const marketing = 'soolgyul-marketing-v1';
}

/// [other] is a member who would rather not say.
enum ProfileGender { male, female, other }

class AccountCompletionDraft {
  const AccountCompletionDraft({
    this.birthYear,
    this.birthMonth,
    this.birthDay,
    this.gender,
    this.adultAgeConfirmed = false,
    this.termsAccepted = false,
    this.privacyAccepted = false,
    this.marketingOptIn = false,
  });

  static const oldestBirthYear = 1900;

  final int? birthYear;
  final int? birthMonth;
  final int? birthDay;

  DateTime? get birthDate {
    final year = birthYear;
    final month = birthMonth;
    final day = birthDay;
    if (year == null || month == null || day == null) return null;
    final date = DateTime(year, month, day);
    return date.year == year && date.month == month && date.day == day
        ? date
        : null;
  }

  final ProfileGender? gender;
  final bool adultAgeConfirmed;
  final bool termsAccepted;
  final bool privacyAccepted;
  final bool marketingOptIn;

  static int latestEligibleBirthYear([DateTime? now]) =>
      (now ?? DateTime.now()).year - 19;

  bool get hasEligibleBirthYear {
    final value = birthYear;
    return value != null &&
        value >= oldestBirthYear &&
        value <= latestEligibleBirthYear();
  }

  bool get hasRequiredAgreements =>
      adultAgeConfirmed && termsAccepted && privacyAccepted;

  bool get canComplete =>
      hasEligibleBirthYear &&
      birthDate != null &&
      gender != null &&
      hasRequiredAgreements;

  AccountCompletionDraft copyWith({
    int? birthYear,
    int? birthMonth,
    int? birthDay,
    bool clearBirthDate = false,
    ProfileGender? gender,
    bool? adultAgeConfirmed,
    bool? termsAccepted,
    bool? privacyAccepted,
    bool? marketingOptIn,
  }) {
    return AccountCompletionDraft(
      birthYear: clearBirthDate ? null : (birthYear ?? this.birthYear),
      birthMonth: clearBirthDate ? null : (birthMonth ?? this.birthMonth),
      birthDay: clearBirthDate ? null : (birthDay ?? this.birthDay),
      gender: gender ?? this.gender,
      adultAgeConfirmed: adultAgeConfirmed ?? this.adultAgeConfirmed,
      termsAccepted: termsAccepted ?? this.termsAccepted,
      privacyAccepted: privacyAccepted ?? this.privacyAccepted,
      marketingOptIn: marketingOptIn ?? this.marketingOptIn,
    );
  }

  AccountCompletionDraft withAllAgreements(bool accepted) {
    return copyWith(
      adultAgeConfirmed: accepted,
      termsAccepted: accepted,
      privacyAccepted: accepted,
      marketingOptIn: accepted,
    );
  }
}
