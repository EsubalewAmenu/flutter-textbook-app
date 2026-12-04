import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_ebook_app/src/common/ads/ad_config.dart';
import 'package:flutter_ebook_app/src/common/ads/ad_service.dart';
import 'package:flutter_ebook_app/src/common/ads/adaptive_ad_banner.dart';
import 'package:flutter_ebook_app/src/common/ads/ios_ad_privacy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class _Consent extends Fake implements ConsentInformation {
  int updates = 0;
  bool allowed = false;

  @override
  void requestConsentInfoUpdate(
    ConsentRequestParameters params,
    OnConsentInfoUpdateSuccessListener success,
    OnConsentInfoUpdateFailureListener failure,
  ) {
    updates++;
    failure(FormError(errorCode: 1, message: 'Offline'));
  }

  @override
  Future<bool> canRequestAds() async => allowed;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final originalConsent = ConsentInformation.instance;

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    ConsentInformation.instance = originalConsent;
  });

  test(
    'Android retains its existing ad units and request behavior',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(
        AdConfig.bannerUnitId(AdBannerPlacement.landing),
        'ca-app-pub-8011674951494696/8312993039',
      );
      expect(
        AdConfig.appOpenUnitId,
        'ca-app-pub-8011674951494696/7689241143',
      );
      expect(
        AdConfig.rewardedUnitId,
        'ca-app-pub-8011674951494696/2726130955',
      );
      expect(IosAdPrivacy.request.nonPersonalizedAds, isNull);
      expect(await IosAdPrivacy.canRequestAds(), isTrue);
    },
  );

  testWidgets('iOS fails closed when consent cannot be obtained',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final consent = _Consent();
    ConsentInformation.instance = consent;
    final adCalls = <MethodCall>[];
    const channel = MethodChannel('plugins.flutter.io/google_mobile_ads');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      adCalls.add(call);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    final initialization = AdService.instance.initialize();
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: AdaptiveAdBanner(placement: AdBannerPlacement.landing),
      ),
    );
    await tester.pump();
    await initialization;
    expect(await IosAdPrivacy.canRequestAds(), isFalse);
    expect(adCalls, isEmpty);
    expect(consent.updates, 1);
    expect(IosAdPrivacy.request.nonPersonalizedAds, isTrue);

    consent.allowed = true;
    expect(await IosAdPrivacy.canRequestAds(), isTrue);
    expect(consent.updates, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = null;
  });
}
