import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_ebook_app/src/common/ads/ad_config.dart';
import 'package:flutter_ebook_app/src/common/ads/ios_ad_privacy.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

enum RewardedAdResult { earned, dismissed, unavailable }

class AdService {
  AdService._();

  static final instance = AdService._();

  static const _appOpenLifetime = Duration(hours: 4);

  AppOpenAd? _appOpenAd;
  RewardedAd? _rewardedAd;
  DateTime? _appOpenLoadedAt;
  StreamSubscription<AppState>? _appStateSubscription;
  Future<void>? _initializationFuture;
  Future<void>? _appOpenLoadFuture;
  bool _initialOpenHandled = false;
  bool _isShowingFullScreenAd = false;

  Future<void> initialize() async {
    if (!AdConfig.isSupported) return;
    return _initializationFuture ??= _initialize();
  }

  Future<void> _initialize() async {
    if (!await IosAdPrivacy.canRequestAds()) return;
    await MobileAds.instance.initialize();
    unawaited(_loadAppOpenAd());
    _loadRewardedAd();
  }

  Future<void> _loadAppOpenAd() {
    if (IosAdPrivacy.applies) return _loadConsentedAppOpenAd();
    return _loadAppOpenAdUnchecked();
  }

  Future<void> _loadConsentedAppOpenAd() async {
    if (!await IosAdPrivacy.canRequestAds()) return;
    await _loadAppOpenAdUnchecked();
  }

  Future<void> _loadAppOpenAdUnchecked() {
    if (_appOpenAd != null || !AdConfig.isSupported) {
      return Future.value();
    }
    final existingLoad = _appOpenLoadFuture;
    if (existingLoad != null) return existingLoad;
    final loaded = Completer<void>();
    _appOpenLoadFuture = loaded.future;
    AppOpenAd.load(
      adUnitId: AdConfig.appOpenUnitId,
      request: IosAdPrivacy.request,
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          _appOpenAd = ad;
          _appOpenLoadedAt = DateTime.now();
          _appOpenLoadFuture = null;
          loaded.complete();
        },
        onAdFailedToLoad: (_) {
          _appOpenAd = null;
          _appOpenLoadFuture = null;
          loaded.complete();
        },
      ),
    );
    return loaded.future;
  }

  Future<void> showInitialAppOpenAd() async {
    if (!AdConfig.isSupported || _initialOpenHandled) return;
    _initialOpenHandled = true;
    await initialize();
    await _loadAppOpenAd().timeout(
      const Duration(seconds: 2),
      onTimeout: () {},
    );
    await _showAppOpenAdIfAvailable();
    await AppStateEventNotifier.startListening();
    _appStateSubscription ??=
        AppStateEventNotifier.appStateStream.listen((state) {
      if (state == AppState.foreground) {
        unawaited(_showAppOpenAdIfAvailable());
      }
    });
  }

  Future<void> _showAppOpenAdIfAvailable() async {
    final ad = _appOpenAd;
    if (ad == null || _isShowingFullScreenAd) {
      unawaited(_loadAppOpenAd());
      return;
    }
    final loadedAt = _appOpenLoadedAt;
    if (loadedAt == null ||
        DateTime.now().difference(loadedAt) >= _appOpenLifetime) {
      ad.dispose();
      _appOpenAd = null;
      unawaited(_loadAppOpenAd());
      return;
    }

    final dismissed = Completer<void>();
    _appOpenAd = null;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) => _isShowingFullScreenAd = true,
      onAdDismissedFullScreenContent: (ad) {
        _isShowingFullScreenAd = false;
        ad.dispose();
        if (!dismissed.isCompleted) dismissed.complete();
        unawaited(_loadAppOpenAd());
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        _isShowingFullScreenAd = false;
        ad.dispose();
        if (!dismissed.isCompleted) dismissed.complete();
        unawaited(_loadAppOpenAd());
      },
    );
    try {
      await ad.show();
    } catch (_) {
      _isShowingFullScreenAd = false;
      ad.dispose();
      if (!dismissed.isCompleted) dismissed.complete();
      unawaited(_loadAppOpenAd());
    }
    await dismissed.future;
  }

  void _loadRewardedAd() {
    if (IosAdPrivacy.applies) {
      unawaited(_loadConsentedRewardedAd());
      return;
    }
    _loadRewardedAdUnchecked();
  }

  Future<void> _loadConsentedRewardedAd() async {
    if (!await IosAdPrivacy.canRequestAds()) return;
    _loadRewardedAdUnchecked();
  }

  void _loadRewardedAdUnchecked() {
    if (_rewardedAd != null || !AdConfig.isSupported) return;
    RewardedAd.load(
      adUnitId: AdConfig.rewardedUnitId,
      request: IosAdPrivacy.request,
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) => _rewardedAd = ad,
        onAdFailedToLoad: (_) => _rewardedAd = null,
      ),
    );
  }

  Future<RewardedAdResult> showQuizRewardedAd() async {
    return _showRewardedAd();
  }

  Future<RewardedAdResult> showMultiplayerEntryRewardedAd() async {
    return _showRewardedAd();
  }

  Future<RewardedAdResult> _showRewardedAd() async {
    final ad = _rewardedAd;
    if (ad == null || _isShowingFullScreenAd) {
      _loadRewardedAd();
      return RewardedAdResult.unavailable;
    }

    final result = Completer<RewardedAdResult>();
    var earnedReward = false;
    _rewardedAd = null;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) => _isShowingFullScreenAd = true,
      onAdDismissedFullScreenContent: (ad) {
        _isShowingFullScreenAd = false;
        ad.dispose();
        if (!result.isCompleted) {
          result.complete(
            earnedReward ? RewardedAdResult.earned : RewardedAdResult.dismissed,
          );
        }
        _loadRewardedAd();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        _isShowingFullScreenAd = false;
        ad.dispose();
        if (!result.isCompleted) {
          result.complete(RewardedAdResult.unavailable);
        }
        _loadRewardedAd();
      },
    );
    ad.setImmersiveMode(true);
    try {
      await ad.show(
        onUserEarnedReward: (_, __) => earnedReward = true,
      );
    } catch (_) {
      _isShowingFullScreenAd = false;
      ad.dispose();
      _loadRewardedAd();
      return RewardedAdResult.unavailable;
    }
    return result.future;
  }

  @visibleForTesting
  void dispose() {
    _appStateSubscription?.cancel();
    _appOpenAd?.dispose();
    _rewardedAd?.dispose();
  }
}
