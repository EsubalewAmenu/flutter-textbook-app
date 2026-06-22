import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_ebook_app/src/features/settings/presentation/notifiers/notifiers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
          return ListTile(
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
          );
        }

        final name = account.displayName?.trim();
        final firstName = name == null || name.isEmpty
            ? null
            : name.split(RegExp(r'\s+')).first;
        return ListTile(
          leading: CircleAvatar(
            foregroundImage: account.photoUrl == null
                ? null
                : NetworkImage(account.photoUrl!),
            child: account.photoUrl == null
                ? Text(_accountInitial(account.displayName, account.email))
                : null,
          ),
          title: Text(firstName == null ? 'Hello' : 'Hello $firstName'),
          subtitle: Text(account.email),
          trailing: PopupMenuButton<_AccountAction>(
            tooltip: 'Account options',
            icon: const Icon(Icons.more_vert),
            onSelected: (action) {
              if (action == _AccountAction.signOut) {
                _runAccountAction(context, notifier.signOut);
              }
            },
            itemBuilder: (_) => const [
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
    return value.trim().substring(0, 1).toUpperCase();
  }

  static String _accountErrorMessage(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('configuration') || message.contains('clientid')) {
      return 'Google Sign-In is not configured correctly.';
    }
    return 'Could not connect to Google. Please try again.';
  }
}

enum _AccountAction { signOut }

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
