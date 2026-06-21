// ignore_for_file: avoid_classes_with_only_static_members

import 'package:flutter/foundation.dart';

enum AdBannerPlacement {
  landing,
  gradeBooks,
  bookDetails,
  download,
  reader,
  quiz,
}

abstract final class AdConfig {
  static const _androidTestBanner = 'ca-app-pub-3940256099942544/9214589741';
  static const _iosTestBanner = 'ca-app-pub-3940256099942544/2435281174';
  static const _androidTestAppOpen = 'ca-app-pub-3940256099942544/9257395921';
  static const _iosTestAppOpen = 'ca-app-pub-3940256099942544/5575463023';
  static const _androidTestRewarded = 'ca-app-pub-3940256099942544/5224354917';
  static const _iosTestRewarded = 'ca-app-pub-3940256099942544/1712485313';

  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static String bannerUnitId(AdBannerPlacement placement) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return switch (placement) {
        AdBannerPlacement.landing => const String.fromEnvironment(
            'ADMOB_IOS_BANNER_LANDING_ID',
            defaultValue: _iosTestBanner,
          ),
        AdBannerPlacement.gradeBooks => const String.fromEnvironment(
            'ADMOB_IOS_BANNER_GRADE_BOOKS_ID',
            defaultValue: _iosTestBanner,
          ),
        AdBannerPlacement.bookDetails => const String.fromEnvironment(
            'ADMOB_IOS_BANNER_BOOK_DETAILS_ID',
            defaultValue: _iosTestBanner,
          ),
        AdBannerPlacement.download => const String.fromEnvironment(
            'ADMOB_IOS_BANNER_DOWNLOAD_ID',
            defaultValue: _iosTestBanner,
          ),
        AdBannerPlacement.reader => const String.fromEnvironment(
            'ADMOB_IOS_BANNER_READER_ID',
            defaultValue: _iosTestBanner,
          ),
        AdBannerPlacement.quiz => const String.fromEnvironment(
            'ADMOB_IOS_BANNER_QUIZ_ID',
            defaultValue: _iosTestBanner,
          ),
      };
    }

    return switch (placement) {
      AdBannerPlacement.landing => const String.fromEnvironment(
          'ADMOB_ANDROID_BANNER_LANDING_ID',
          defaultValue: _androidTestBanner,
        ),
      AdBannerPlacement.gradeBooks => const String.fromEnvironment(
          'ADMOB_ANDROID_BANNER_GRADE_BOOKS_ID',
          defaultValue: _androidTestBanner,
        ),
      AdBannerPlacement.bookDetails => const String.fromEnvironment(
          'ADMOB_ANDROID_BANNER_BOOK_DETAILS_ID',
          defaultValue: _androidTestBanner,
        ),
      AdBannerPlacement.download => const String.fromEnvironment(
          'ADMOB_ANDROID_BANNER_DOWNLOAD_ID',
          defaultValue: _androidTestBanner,
        ),
      AdBannerPlacement.reader => const String.fromEnvironment(
          'ADMOB_ANDROID_BANNER_READER_ID',
          defaultValue: _androidTestBanner,
        ),
      AdBannerPlacement.quiz => const String.fromEnvironment(
          'ADMOB_ANDROID_BANNER_QUIZ_ID',
          defaultValue: _androidTestBanner,
        ),
    };
  }

  static String get appOpenUnitId => defaultTargetPlatform == TargetPlatform.iOS
      ? const String.fromEnvironment(
          'ADMOB_IOS_APP_OPEN_ID',
          defaultValue: _iosTestAppOpen,
        )
      : const String.fromEnvironment(
          'ADMOB_ANDROID_APP_OPEN_ID',
          defaultValue: _androidTestAppOpen,
        );

  static String get rewardedUnitId =>
      defaultTargetPlatform == TargetPlatform.iOS
          ? const String.fromEnvironment(
              'ADMOB_IOS_REWARDED_QUIZ_ID',
              defaultValue: _iosTestRewarded,
            )
          : const String.fromEnvironment(
              'ADMOB_ANDROID_REWARDED_QUIZ_ID',
              defaultValue: _androidTestRewarded,
            );
}
