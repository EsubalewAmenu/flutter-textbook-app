// ignore_for_file: avoid_classes_with_only_static_members

import 'package:flutter/foundation.dart';

enum AdBannerPlacement {
  landing,
  gradeBooks,
  bookDetails,
  download,
  reader,
  quiz,
  multiplayerHome,
  multiplayerLobby,
}

abstract final class AdConfig {
  // Test unit id
  // static const _androidHomeBanner = 'ca-app-pub-3940256099942544/9214589741';
  // static const _androidGradeBookBanner = 'ca-app-pub-3940256099942544/9214589741';
  // static const _androidBookDetailsBanner = 'ca-app-pub-3940256099942544/9214589741';
  // static const _androidDownloadBanner = 'ca-app-pub-3940256099942544/9214589741';
  // static const _androidReaderBanner = 'ca-app-pub-3940256099942544/9214589741';
  // static const _androidQuizBanner = 'ca-app-pub-3940256099942544/9214589741';
  // static const _androidMultiplayerHomeBanner = 'ca-app-pub-3940256099942544/9214589741';
  // static const _androidMultiplayerLobbyBanner = 'ca-app-pub-3940256099942544/9214589741';
  // static const _androidAppOpen = 'ca-app-pub-3940256099942544/9257395921';
  // static const _androidRewarded = 'ca-app-pub-3940256099942544/5224354917';

  // corrent android unit id

  static const _androidHomeBanner = 'ca-app-pub-8011674951494696/8312993039';
  static const _androidGradeBookBanner =
      'ca-app-pub-8011674951494696/3605507555';
  static const _androidBookDetailsBanner =
      'ca-app-pub-8011674951494696/7079802411';
  static const _androidDownloadBanner =
      'ca-app-pub-8011674951494696/4170948875';
  static const _androidReaderBanner = 'ca-app-pub-8011674951494696/6604490262';
  static const _androidQuizBanner = 'ca-app-pub-8011674951494696/2665245253';
  static const _androidMultiplayerHomeBanner =
      'ca-app-pub-8011674951494696/4370871298';
  static const _androidMultiplayerLobbyBanner =
      'ca-app-pub-8011674951494696/7957772839';
  static const _androidAppOpen = 'ca-app-pub-8011674951494696/7689241143';
  static const _androidRewarded = 'ca-app-pub-8011674951494696/2726130955';

  // corrent IOS unit id

  static const _iosTestBanner = 'ca-app-pub-3940256099942544/2435281174';
  static const _iosTestAppOpen = 'ca-app-pub-3940256099942544/5575463023';
  static const _iosTestRewarded = 'ca-app-pub-3940256099942544/1712485313';
  static const _iosBanner =
      kReleaseMode ? 'ca-app-pub-8011674951494696/1106404278' : _iosTestBanner;
  static const _iosAppOpen =
      kReleaseMode ? 'ca-app-pub-8011674951494696/8793322601' : _iosTestAppOpen;
  static const _iosRewarded = kReleaseMode
      ? 'ca-app-pub-8011674951494696/6374383685'
      : _iosTestRewarded;

  static bool get isSupported =>
      !kIsWeb &&
      !(defaultTargetPlatform == TargetPlatform.iOS &&
          kDebugMode &&
          const bool.fromEnvironment('IOS_SCREENSHOT_MODE')) &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static String bannerUnitId(AdBannerPlacement placement) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return switch (placement) {
        AdBannerPlacement.landing => const String.fromEnvironment(
            'ADMOB_IOS_BANNER_LANDING_ID',
            defaultValue: _iosBanner,
          ),
        AdBannerPlacement.gradeBooks => const String.fromEnvironment(
            'ADMOB_IOS_BANNER_GRADE_BOOKS_ID',
            defaultValue: _iosBanner,
          ),
        AdBannerPlacement.bookDetails => const String.fromEnvironment(
            'ADMOB_IOS_BANNER_BOOK_DETAILS_ID',
            defaultValue: _iosBanner,
          ),
        AdBannerPlacement.download => const String.fromEnvironment(
            'ADMOB_IOS_BANNER_DOWNLOAD_ID',
            defaultValue: _iosBanner,
          ),
        AdBannerPlacement.reader => const String.fromEnvironment(
            'ADMOB_IOS_BANNER_READER_ID',
            defaultValue: _iosBanner,
          ),
        AdBannerPlacement.quiz => const String.fromEnvironment(
            'ADMOB_IOS_BANNER_QUIZ_ID',
            defaultValue: _iosBanner,
          ),
        AdBannerPlacement.multiplayerHome => const String.fromEnvironment(
            'ADMOB_IOS_BANNER_MULTIPLAYER_HOME_ID',
            defaultValue: _iosBanner,
          ),
        AdBannerPlacement.multiplayerLobby => const String.fromEnvironment(
            'ADMOB_IOS_BANNER_MULTIPLAYER_LOBBY_ID',
            defaultValue: _iosBanner,
          ),
      };
    }

    return switch (placement) {
      AdBannerPlacement.landing => const String.fromEnvironment(
          'ADMOB_ANDROID_BANNER_LANDING_ID',
          defaultValue: _androidHomeBanner,
        ),
      AdBannerPlacement.gradeBooks => const String.fromEnvironment(
          'ADMOB_ANDROID_BANNER_GRADE_BOOKS_ID',
          defaultValue: _androidGradeBookBanner,
        ),
      AdBannerPlacement.bookDetails => const String.fromEnvironment(
          'ADMOB_ANDROID_BANNER_BOOK_DETAILS_ID',
          defaultValue: _androidBookDetailsBanner,
        ),
      AdBannerPlacement.download => const String.fromEnvironment(
          'ADMOB_ANDROID_BANNER_DOWNLOAD_ID',
          defaultValue: _androidDownloadBanner,
        ),
      AdBannerPlacement.reader => const String.fromEnvironment(
          'ADMOB_ANDROID_BANNER_READER_ID',
          defaultValue: _androidReaderBanner,
        ),
      AdBannerPlacement.quiz => const String.fromEnvironment(
          'ADMOB_ANDROID_BANNER_QUIZ_ID',
          defaultValue: _androidQuizBanner,
        ),
      AdBannerPlacement.multiplayerHome => const String.fromEnvironment(
          'ADMOB_ANDROID_BANNER_MULTIPLAYER_HOME_ID',
          defaultValue: _androidMultiplayerHomeBanner,
        ),
      AdBannerPlacement.multiplayerLobby => const String.fromEnvironment(
          'ADMOB_ANDROID_BANNER_MULTIPLAYER_LOBBY_ID',
          defaultValue: _androidMultiplayerLobbyBanner,
        ),
    };
  }

  static String get appOpenUnitId => defaultTargetPlatform == TargetPlatform.iOS
      ? const String.fromEnvironment(
          'ADMOB_IOS_APP_OPEN_ID',
          defaultValue: _iosAppOpen,
        )
      : const String.fromEnvironment(
          'ADMOB_ANDROID_APP_OPEN_ID',
          defaultValue: _androidAppOpen,
        );

  static String get rewardedUnitId =>
      defaultTargetPlatform == TargetPlatform.iOS
          ? const String.fromEnvironment(
              'ADMOB_IOS_REWARDED_QUIZ_ID',
              defaultValue: _iosRewarded,
            )
          : const String.fromEnvironment(
              'ADMOB_ANDROID_REWARDED_QUIZ_ID',
              defaultValue: _androidRewarded,
            );
}
