import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

const _googleWebClientId = String.fromEnvironment(
  'GOOGLE_WEB_CLIENT_ID',
  defaultValue:
      '383170960370-riop6bnskcl9oleo1rg0oppq86ru7dul.apps.googleusercontent.com',
);
const _googleDebugWebClientId =
    '924950298904-idfco62fpgu65naq9mb8oa6ij8evji5t.apps.googleusercontent.com';
const _googleIosClientId = String.fromEnvironment(
  'GOOGLE_IOS_CLIENT_ID',
  defaultValue:
      '383170960370-125ksf9muj1ehr1hv7vg0kk9rt0e2n6e.apps.googleusercontent.com',
);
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
    if (restore == null) return null;
    final account = await restore;
    await _syncFirebaseAccount(account);
    return account;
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
      await _syncFirebaseAccount(account);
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
      if (AppFirebase.isReady) await FirebaseAuth.instance.signOut();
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
      return kDebugMode ? _googleDebugWebClientId : _googleWebClientId;
    }
    return null;
  }

  void _handleAuthenticationEvent(GoogleSignInAuthenticationEvent event) {
    switch (event) {
      case GoogleSignInAuthenticationEventSignIn():
        unawaited(_applySignedInAccount(event.user));
      case GoogleSignInAuthenticationEventSignOut():
        state = const AsyncData(null);
    }
  }

  void _handleAuthenticationError(Object error, StackTrace stackTrace) {
    state = AsyncError(error, stackTrace);
  }

  Future<void> _applySignedInAccount(GoogleSignInAccount account) async {
    try {
      await _syncFirebaseAccount(account);
      state = AsyncData(account);
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
    }
  }

  Future<void> _syncFirebaseAccount(GoogleSignInAccount? account) async {
    if (!AppFirebase.isReady || account == null) return;
    final idToken = account.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw StateError('Google did not return an identity token.');
    }
    final credential = GoogleAuthProvider.credential(idToken: idToken);
    await FirebaseAuth.instance.signInWithCredential(credential);
  }
}
