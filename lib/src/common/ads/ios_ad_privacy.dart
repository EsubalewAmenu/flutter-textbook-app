// ignore_for_file: avoid_classes_with_only_static_members

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// iOS release ads wait for Google's current consent decision.
abstract final class IosAdPrivacy {
  static Future<void>? _update;

  static bool get applies =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static Future<bool> canRequestAds() async {
    if (!applies) return true;
    try {
      await (_update ??= _updateConsent());
      return await ConsentInformation.instance.canRequestAds();
    } catch (_) {
      return false;
    }
  }

  static Future<void> _updateConsent() async {
    // Consent forms need the Flutter view to be attached before presentation.
    await WidgetsBinding.instance.endOfFrame;
    final completed = Completer<void>();
    void finish() {
      if (!completed.isCompleted) completed.complete();
    }

    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => ConsentForm.loadAndShowConsentFormIfRequired((_) => finish()),
      (_) => finish(),
    );
    await completed.future;
  }

  static Future<bool> privacyOptionsRequired() async {
    if (!applies) return false;
    try {
      await (_update ??= _updateConsent());
      return await ConsentInformation.instance
              .getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } catch (_) {
      return false;
    }
  }

  static Future<void> showPrivacyOptions() =>
      ConsentForm.showPrivacyOptionsForm((_) {});

  // iOS uses contextual ads without requesting cross-app tracking permission.
  static AdRequest get request =>
      applies ? const AdRequest(nonPersonalizedAds: true) : const AdRequest();
}
