import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:url_launcher/url_launcher.dart';

@RoutePage()
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  static final Uri _telegramGroupUrl =
      Uri.parse('https://t.me/EthiopianTextbooks');

  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _prepareApp();
  }

  Future<void> _prepareApp() async {
    setState(() {
      _error = null;
      _loading = true;
    });

    try {
      await Future.wait([
        LocalCatalogStore.ensureCatalogDownloaded(),
        Future<void>.delayed(const Duration(seconds: 2)),
      ]);
      await AdService.instance.showInitialAppOpenAd();
      if (!mounted) return;
      context.router.replace(const TabsRoute());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load. Check your connection and retry.';
        _loading = false;
      });
    }
  }

  Future<void> _openTelegramGroup() async {
    await launchUrl(
      _telegramGroupUrl,
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.theme.colorScheme;

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Image.asset(
                'assets/images/logo.png',
                height: 300.0,
                width: 300.0,
              ),
              const SizedBox(height: 24),
              TextButton.icon(
                onPressed: _openTelegramGroup,
                icon: const Icon(Icons.groups_rounded),
                label: const Text('Join @EthiopianTextbooks'),
                style: TextButton.styleFrom(
                  foregroundColor: colorScheme.primary,
                  textStyle: context.theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              if (_loading) const CircularProgressIndicator(),
              if (_error != null) ...[
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.theme.colorScheme.error),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _prepareApp,
                  child: const Text('Retry'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
