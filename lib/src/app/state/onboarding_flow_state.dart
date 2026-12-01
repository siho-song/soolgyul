import '../../features/onboarding/data/onboarding_entry_draft.dart';
import '../../features/profile/data/profile_setup_draft.dart';
import '../../features/profile/data/account_completion_draft.dart';
import 'sensory_session.dart';

class OnboardingFlowState {
  OnboardingFlowState.initial()
    : entryDraft = const OnboardingEntryDraft.fromFeelingOnly(),
      profileSetupDraft = ProfileSetupDraft(displayName: ''),
      accountCompletionDraft = const AccountCompletionDraft();

  OnboardingEntryDraft entryDraft;
  ProfileSetupDraft profileSetupDraft;
  AccountCompletionDraft accountCompletionDraft;
  final SensorySession sensory = SensorySession();

  void resetEntry() {
    sensory.clear();
    entryDraft = const OnboardingEntryDraft.fromFeelingOnly();
    clearSetupAnswers();
  }

  /// Forgets what was typed into the sign-up questions and terms.
  void clearSetupAnswers() {
    profileSetupDraft = ProfileSetupDraft(displayName: '');
    accountCompletionDraft = const AccountCompletionDraft();
  }

  /// A first record started anew: the drink and the answers of one left
  /// before go, as they do for every record after it.
  void startEntry() {
    sensory.clear();
    entryDraft = const OnboardingEntryDraft.fromFeelingOnly();
  }

  /// Keeps profile data; clears product-dependent input, unless the drink
  /// is the one already being answered about.
  void startWith(OnboardingEntryDraft nextEntryDraft) {
    final next = nextEntryDraft.drinkSelection?.catalogId;
    sensory.keepFor(
      sameDrink: next != null && next == entryDraft.drinkSelection?.catalogId,
    );
    entryDraft = nextEntryDraft;
  }

  void updateProfile(ProfileSetupDraft updatedDraft) {
    profileSetupDraft = updatedDraft;
  }

  void updateAccountCompletion(AccountCompletionDraft updatedDraft) {
    accountCompletionDraft = updatedDraft;
  }
}
