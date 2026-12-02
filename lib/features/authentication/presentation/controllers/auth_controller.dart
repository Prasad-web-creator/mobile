import 'package:claimsupport/core/localization/locale_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:claimsupport/core/providers.dart';
import 'package:claimsupport/features/authentication/data/models/user.dart';

final authProvider = AsyncNotifierProvider<AuthNotifier, User?>(() {
  return AuthNotifier();
});

class AuthNotifier extends AsyncNotifier<User?> {
  @override
  Future<User?> build() async {
    return _fetchUser();
  }

  Future<User?> _fetchUser() async {
    final repository = ref.read(authRepositoryProvider);
    final activeRef = ref;
    final locale = ref.read(localeProvider.notifier);
    final requestedAtRevision = locale.revision;
    var user = await repository.getMe();
    // While the app is English-only, move accounts that chose Tamil earlier back to
    // English so the backend writes their reports in English too.
    if (!LocaleNotifier.selectionEnabled && user.preferredLanguage != null && user.preferredLanguage != 'en') {
      try {
        user = await repository.updateLanguage('en');
      } catch (_) {
        // Best effort: the app itself still shows English.
      }
    }
    if (activeRef.mounted) {
      await locale.restoreFromProfile(user.preferredLanguage, requestedAtRevision: requestedAtRevision);
    }
    return user;
  }

  Future<void> updateLanguage(String language) async {
    final activeRef = ref;
    final updatedUser = await ref.read(authRepositoryProvider).updateLanguage(language);
    if (activeRef.mounted) state = AsyncData(updatedUser);
  }

  Future<void> updateProfile(String name, String email) async {
    final hasAccount = state.value != null;
    final activeRef = ref;
    if (!hasAccount) state = const AsyncLoading();
    try {
      final repository = ref.read(authRepositoryProvider);
      final updatedUser = await repository.updateProfile(name, email);
      if (activeRef.mounted) state = AsyncData(updatedUser);
    } catch (err, stack) {
      if (activeRef.mounted && !hasAccount) state = AsyncError(err, stack);
      rethrow;
    }
  }
}
