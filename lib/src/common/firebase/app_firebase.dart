import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class AppFirebase {
  AppFirebase._();

  static const projectId = 'textbooks-12d4c';
  static const projectNumber = '383170960370';
  static const functionsRegion = 'europe-west1';

  static const _apiKeyOverride = String.fromEnvironment('FIREBASE_API_KEY');
  static const _androidApiKey = 'AIzaSyDtDo6_ulTMp4w14UP1PH--YIOk9vOr6yk';
  static const _iosApiKey = 'AIzaSyB8KBxFHJY7ThU0z9qPXK2lV4wc26QixDc';
  static const _webApiKey = 'AIzaSyC2x8aXHXTC536LhOxZ81A0i1yhUeOwPqE';
  static const _androidAppId = String.fromEnvironment(
    'FIREBASE_ANDROID_APP_ID',
    defaultValue: '1:383170960370:android:d7bf570005b304e259696b',
  );
  static const _iosAppId = String.fromEnvironment(
    'FIREBASE_IOS_APP_ID',
    defaultValue: '1:383170960370:ios:7927db7f4f9f48b059696b',
  );
  static const _webAppId = String.fromEnvironment(
    'FIREBASE_WEB_APP_ID',
    defaultValue: '1:383170960370:web:40df7409908aaa3d59696b',
  );
  static const _useEmulators = bool.fromEnvironment('USE_FIREBASE_EMULATORS');

  static bool _ready = false;
  static Object? _initializationError;

  static bool get isReady => _ready;
  static Object? get initializationError => _initializationError;

  static bool get isConfigured => _apiKey.isNotEmpty && _appId.isNotEmpty;

  static FirebaseFunctions get functions => FirebaseFunctions.instanceFor(
        app: Firebase.app(),
        region: functionsRegion,
      );

  static Future<void> initialize() async {
    if (!isConfigured) return;
    try {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: _apiKey,
          appId: _appId,
          messagingSenderId: projectNumber,
          projectId: projectId,
          storageBucket: '$projectId.firebasestorage.app',
        ),
      );
      if (_useEmulators) {
        await _connectToEmulators();
      } else if (!kIsWeb) {
        await FirebaseAppCheck.instance.activate(
          providerAndroid: kDebugMode
              ? const AndroidDebugProvider()
              : const AndroidPlayIntegrityProvider(),
          providerApple: kDebugMode
              ? const AppleDebugProvider()
              : const AppleAppAttestProvider(),
        );
      }
      _ready = true;
    } catch (error) {
      _initializationError = error;
    }
  }

  static String get _appId {
    if (kIsWeb) return _webAppId;
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return _iosAppId;
      case TargetPlatform.android:
        return _androidAppId;
      case TargetPlatform.linux:
      case TargetPlatform.windows:
      case TargetPlatform.fuchsia:
        return '';
    }
  }

  static String get _apiKey {
    if (_apiKeyOverride.isNotEmpty) return _apiKeyOverride;
    if (kIsWeb) return _webApiKey;
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return _iosApiKey;
      case TargetPlatform.android:
        return _androidApiKey;
      case TargetPlatform.linux:
      case TargetPlatform.windows:
      case TargetPlatform.fuchsia:
        return '';
    }
  }

  static Future<void> _connectToEmulators() async {
    final host = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? '10.0.2.2'
        : 'localhost';
    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
    functions.useFunctionsEmulator(host, 5001);
  }
}
