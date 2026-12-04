import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_ebook_app/src/common/ads/ad_config.dart';
import 'package:flutter_ebook_app/src/common/ads/ios_ad_privacy.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdaptiveAdBanner extends StatelessWidget {
  const AdaptiveAdBanner({
    super.key,
    required this.placement,
    this.padding = EdgeInsets.zero,
    this.loadDelay = Duration.zero,
    this.useStandardAnchoredSize = false,
  });

  final AdBannerPlacement placement;
  final EdgeInsetsGeometry padding;
  final Duration loadDelay;
  final bool useStandardAnchoredSize;

  @override
  Widget build(BuildContext context) {
    if (!AdConfig.isSupported) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final width = availableWidth.floor();
        if (width <= 0) return const SizedBox.shrink();
        return Padding(
          padding: padding,
          child: _AdaptiveBannerForWidth(
            key: ValueKey(
              '${placement.name}:$width:$loadDelay:$useStandardAnchoredSize',
            ),
            width: width,
            adUnitId: AdConfig.bannerUnitId(placement),
            loadDelay: loadDelay,
            useStandardAnchoredSize: useStandardAnchoredSize,
          ),
        );
      },
    );
  }
}

class _AdaptiveBannerForWidth extends StatefulWidget {
  const _AdaptiveBannerForWidth({
    super.key,
    required this.width,
    required this.adUnitId,
    required this.loadDelay,
    required this.useStandardAnchoredSize,
  });

  final int width;
  final String adUnitId;
  final Duration loadDelay;
  final bool useStandardAnchoredSize;

  @override
  State<_AdaptiveBannerForWidth> createState() =>
      _AdaptiveBannerForWidthState();
}

class _AdaptiveBannerForWidthState extends State<_AdaptiveBannerForWidth> {
  BannerAd? _banner;

  @override
  void initState() {
    super.initState();
    unawaited(_loadBanner());
  }

  Future<void> _loadBanner() async {
    if (IosAdPrivacy.applies && !await IosAdPrivacy.canRequestAds()) return;
    if (!mounted) return;
    if (widget.loadDelay > Duration.zero) {
      await Future<void>.delayed(widget.loadDelay);
      if (!mounted) return;
    }
    final AnchoredAdaptiveBannerAdSize? size;
    if (widget.useStandardAnchoredSize) {
      // This remains Google's documented Flutter banner size API.
      // ignore: deprecated_member_use
      size = await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(
        widget.width,
      );
    } else {
      size = await AdSize.getLargeAnchoredAdaptiveBannerAdSize(widget.width);
    }
    if (size == null || !mounted) return;

    final banner = BannerAd(
      adUnitId: widget.adUnitId,
      request: IosAdPrivacy.request,
      size: size,
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() => _banner = ad as BannerAd);
        },
        onAdFailedToLoad: (ad, _) => ad.dispose(),
      ),
    );
    await banner.load();
  }

  @override
  void dispose() {
    _banner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banner = _banner;
    if (banner == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: banner.size.width.toDouble(),
        height: banner.size.height.toDouble(),
        child: AdWidget(ad: banner),
      ),
    );
  }
}
