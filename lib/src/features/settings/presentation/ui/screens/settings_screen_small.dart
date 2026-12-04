import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_ebook_app/src/common/ads/ios_ad_privacy.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_ebook_app/src/features/settings/presentation/notifiers/notifiers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsScreenSmall extends StatefulWidget {
  const SettingsScreenSmall({super.key});

  @override
  State<SettingsScreenSmall> createState() => _SettingsScreenSmallState();
}

class _SettingsScreenSmallState extends State<SettingsScreenSmall> {
  List<Map<String, dynamic>> items = [];

  @override
  void initState() {
    super.initState();
    items = [
      {
        'icon': Icons.favorite_border,
        'title': 'Favorites',
        'function': () => _pushPage(const FavoritesRoute()),
      },
      {
        'icon': Icons.download_outlined,
        'title': 'Downloads',
        'function': () => _pushPage(const DownloadsRoute()),
      },
      {
        'icon': Icons.dark_mode_outlined,
        'title': 'Dark Mode',
        'function': null,
      },
      {
        'icon': Icons.info_outline,
        'title': 'About',
        'function': () => showAbout(),
      },
      {
        'icon': Icons.description_outlined,
        'title': 'Open Source Licenses',
        'function': () => _pushPage(const LicensesRoute()),
      },
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: context.isSmallScreen
          ? AppBar(
              centerTitle: true,
              title: const Text('Settings'),
            )
          : null,
      body: Column(
        children: [
          if (!context.isSmallScreen) const SizedBox(height: 30),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: _GoogleAccountTile(),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: Divider(),
          ),
          if (IosAdPrivacy.applies)
            ListTile(
              leading: const Icon(Icons.policy_outlined),
              title: const Text('Privacy Policy'),
              onTap: () => launchUrl(
                Uri.parse('https://datascienceplc.com/privacy-policy'),
                mode: LaunchMode.externalApplication,
              ),
            ),
          if (IosAdPrivacy.applies)
            FutureBuilder<bool>(
              future: IosAdPrivacy.privacyOptionsRequired(),
              builder: (context, snapshot) => snapshot.data == true
                  ? const ListTile(
                      leading: Icon(Icons.privacy_tip_outlined),
                      title: Text('Ad privacy choices'),
                      onTap: IosAdPrivacy.showPrivacyOptions,
                    )
                  : const SizedBox.shrink(),
            ),
          ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            itemBuilder: (BuildContext context, int index) {
              if (items[index]['title'] == 'Dark Mode') {
                return _ThemeSwitch(
                  icon: items[index]['icon'] as IconData,
                  title: items[index]['title'] as String,
                );
              }

              return ListTile(
                onTap: items[index]['function'] as Function(),
                leading: Icon(items[index]['icon'] as IconData),
                title: Text(items[index]['title'] as String),
              );
            },
            separatorBuilder: (BuildContext context, int index) {
              return const Divider();
            },
          ),
        ],
      ),
    );
  }

  void _pushPage(PageRouteInfo route) {
    if (context.isLargeScreen) {
      context.router.replace(route);
    } else {
      context.router.push(route);
    }
  }

  Future<void> showAbout() async {
    return showDialog(
      context: context,
      builder: (_) {
        return AlertDialog(
          title: const Text('About'),
          content: const Text(
            'OpenLeaf is a Simple ebook app by JideGuru using Flutter',
          ),
          actions: <Widget>[
            TextButton(
              style: TextButton.styleFrom(
                textStyle: TextStyle(
                  color: context.theme.colorScheme.secondary,
                ),
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }
}

class _GoogleAccountTile extends ConsumerWidget {
  const _GoogleAccountTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountState = ref.watch(googleAccountNotifierProvider);
    final notifier = ref.read(googleAccountNotifierProvider.notifier);

    return accountState.when(
      loading: () => const ListTile(
        leading: SizedBox.square(
          dimension: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        title: Text('Google Account'),
        subtitle: Text('Checking sign-in status...'),
      ),
      error: (error, _) => ListTile(
        leading: const Icon(Icons.account_circle_outlined),
        title: const Text('Google Account'),
        subtitle: Text(_accountErrorMessage(error)),
        trailing: IconButton(
          tooltip: 'Try again',
          icon: const Icon(Icons.refresh),
          onPressed: () => ref.invalidate(googleAccountNotifierProvider),
        ),
      ),
      data: (account) {
        if (account == null) {
          return Column(
            children: [
              ListTile(
                leading: const Icon(Icons.account_circle_outlined),
                title: const Text('Google Account'),
                subtitle: Text(
                  notifier.isConfigured
                      ? 'Sign in to personalize your experience'
                      : 'Google Sign-In needs app configuration',
                ),
                trailing: TextButton.icon(
                  icon: const Icon(Icons.login),
                  label: const Text('Sign in'),
                  onPressed: notifier.isConfigured
                      ? () => _runAccountAction(context, notifier.signIn)
                      : null,
                ),
              ),
              if (notifier.supportsApple)
                ListTile(
                  leading: const Icon(Icons.apple),
                  title: const Text('Apple Account'),
                  trailing: TextButton.icon(
                    icon: const Icon(Icons.apple),
                    label: const Text('Sign in with Apple'),
                    onPressed: () =>
                        _runAccountAction(context, notifier.signInWithApple),
                  ),
                ),
            ],
          );
        }

        final name = account.displayName?.trim();
        final firstName = name == null || name.isEmpty
            ? null
            : name.split(RegExp(r'\s+')).first;
        return ListTile(
          leading: CircleAvatar(
            foregroundImage: account.photoURL == null
                ? null
                : NetworkImage(account.photoURL!),
            child: account.photoURL == null
                ? Text(
                    _accountInitial(account.displayName, account.email ?? ''),
                  )
                : null,
          ),
          title: Text(firstName == null ? 'Hello' : 'Hello $firstName'),
          subtitle: Text(account.email ?? ''),
          trailing: PopupMenuButton<_AccountAction>(
            tooltip: 'Account options',
            icon: const Icon(Icons.more_vert),
            onSelected: (action) {
              if (action == _AccountAction.signOut) {
                _runAccountAction(context, notifier.signOut);
              } else if (action == _AccountAction.deleteAccount) {
                _confirmDelete(context, notifier);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _AccountAction.deleteAccount,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.delete_outline),
                  title: Text('Delete account'),
                ),
              ),
              PopupMenuItem(
                value: _AccountAction.signOut,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.logout),
                  title: Text('Sign out'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static Future<void> _confirmDelete(
    BuildContext context,
    GoogleAccountNotifier notifier,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'This permanently deletes your account and multiplayer profile and answers. '
          'You will be asked to verify your sign-in. Downloaded books stay on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await _runAccountAction(context, notifier.deleteAccount);
    }
  }

  static Future<void> _runAccountAction(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_accountErrorMessage(error))),
      );
    }
  }

  static String _accountInitial(String? displayName, String email) {
    final value = displayName?.trim().isNotEmpty == true ? displayName! : email;
    return value.trim().isEmpty
        ? 'P'
        : value.trim().substring(0, 1).toUpperCase();
  }

  static String _accountErrorMessage(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('configuration') || message.contains('clientid')) {
      return 'Google Sign-In is not configured correctly.';
    }
    return 'The account action could not be completed. Please try again.';
  }
}

enum _AccountAction { signOut, deleteAccount }

class _ThemeSwitch extends ConsumerWidget {
  final IconData icon;
  final String title;

  const _ThemeSwitch({
    required this.icon,
    required this.title,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentAppTheme = ref.watch(currentAppThemeNotifierProvider);
    return SwitchListTile(
      secondary: Icon(icon),
      title: Text(title),
      value: currentAppTheme.value == CurrentAppTheme.dark,
      onChanged: (isDarkMode) {
        ref
            .read(currentAppThemeNotifierProvider.notifier)
            .updateCurrentAppTheme(isDarkMode);
      },
    );
  }
}
