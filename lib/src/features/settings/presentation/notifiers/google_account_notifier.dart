import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

const _googleWebClientId = String.fromEnvironment(
  'GOOGLE_WEB_CLIENT_ID',
  defaultValue:
      '924950298904-idfco62fpgu65naq9mb8oa6ij8evji5t.apps.googleusercontent.com',
);
const _googleIosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');
Future<void>? _googleSignInInitialization;

final googleAccountNotifierProvider =
    AsyncNotifierProvider<GoogleAccountNotifier, GoogleSignInAccount?>(
  GoogleAccountNotifier.new,
);

class GoogleAccountNotifier extends AsyncNotifier<GoogleSignInAccount?> {
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  StreamSubscription<GoogleSignInAuthenticationEvent>? _subscription;

  bool get isConfigured {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.android) {
      return _googleWebClientId.isNotEmpty;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return _googleIosClientId.isNotEmpty;
    }
    return false;
  }

  @override
  Future<GoogleSignInAccount?> build() async {
    if (!isConfigured) return null;

    await (_googleSignInInitialization ??= _googleSignIn.initialize(
      clientId: _clientId,
      serverClientId: _serverClientId,
    ));
    _subscription = _googleSignIn.authenticationEvents.listen(
      _handleAuthenticationEvent,
      onError: _handleAuthenticationError,
    );
    ref.onDispose(() => _subscription?.cancel());

    final restore = _googleSignIn.attemptLightweightAuthentication();
    return restore == null ? null : await restore;
  }

  Future<void> signIn() async {
    if (!isConfigured) {
      throw StateError('Google Sign-In is not configured for this platform.');
    }
    if (!_googleSignIn.supportsAuthenticate()) {
      throw UnsupportedError(
        'Google Sign-In is not available from this button on this platform.',
      );
    }

    state = const AsyncLoading();
    try {
      final account = await _googleSignIn.authenticate();
      state = AsyncData(account);
    } on GoogleSignInException catch (error, stackTrace) {
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted) {
        state = const AsyncData(null);
        return;
      }
      state = AsyncError(error, stackTrace);
      rethrow;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  Future<void> signOut() async {
    state = const AsyncLoading();
    try {
      await _googleSignIn.signOut();
      state = const AsyncData(null);
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  String? get _clientId {
    if (kIsWeb) return _googleWebClientId;
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return _googleIosClientId;
    }
    return null;
  }

  String? get _serverClientId {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return _googleWebClientId;
    }
    return null;
  }

  void _handleAuthenticationEvent(GoogleSignInAuthenticationEvent event) {
    state = AsyncData(
      switch (event) {
        GoogleSignInAuthenticationEventSignIn() => event.user,
        GoogleSignInAuthenticationEventSignOut() => null,
      },
    );
  }

  void _handleAuthenticationError(Object error, StackTrace stackTrace) {
    state = AsyncError(error, stackTrace);
  }
}
