import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../settings/settings.dart';
import '../shell/banners.dart';
import 'session.dart';
import 'unofficial_notice.dart';

/// First screen when nobody is signed in.
class WelcomePage extends ConsumerStatefulWidget {
  const WelcomePage({super.key});

  @override
  ConsumerState<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends ConsumerState<WelcomePage> {
  bool _startingDemo = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowNotice());
  }

  Future<void> _maybeShowNotice() async {
    if (!mounted || ref.read(settingsProvider).noticeAccepted) return;
    await showUnofficialNotice(context, firstStart: true);
    await ref.read(settingsProvider.notifier).acceptNotice();
  }

  Future<void> _startDemo() async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = AppLocalizations.of(context).demoStartFailed;
    setState(() => _startingDemo = true);
    try {
      // The router switches to the dashboard once the session exists.
      await ref.read(sessionProvider.notifier).startDemo();
    } on Object catch (e, st) {
      debugPrint('Demo start failed: $e\n$st');
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    } finally {
      if (mounted) setState(() => _startingDemo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: l10n.navSettings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: Column(
        children: [
          const UpdateBanner(),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.school_outlined,
                        size: 72,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l10n.appTitle,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.welcomeSubtitle,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 40),
                      FilledButton.icon(
                        icon: const Icon(Icons.login),
                        label: Text(l10n.signIn),
                        onPressed: () => context.push('/login'),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        icon: _startingDemo
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.science_outlined),
                        label: Text(l10n.tryDemo),
                        onPressed: _startingDemo ? null : _startDemo,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
