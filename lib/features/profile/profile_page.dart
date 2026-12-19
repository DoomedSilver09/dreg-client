import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/links.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../auth/password_dialogs.dart';
import '../auth/session.dart';
import '../shell/page_scaffold.dart';
import 'profile_providers.dart';

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return PageScaffold(
      title: l10n.navProfile,
      body: AsyncBody(
        value: ref.watch(profileProvider),
        onRetry: () => ref.invalidate(profileProvider),
        data: (p) => RefreshIndicator(
          onRefresh: () => refreshWithSnack(
            context,
            ref.read(profileProvider.notifier).refresh,
          ),
          child: _ProfileView(profile: p),
        ),
      ),
    );
  }
}

class _ProfileView extends ConsumerWidget {
  const _ProfileView({required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final session = ref.watch(sessionProvider);
    final p = profile;
    final name = p.name ?? session?.config.fullName ?? p.username ?? '';
    final demo = session?.isDemo ?? true;
    return ListView(
      children: [
        MaxWidth(
          width: 720,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Center(
                child: CircleAvatar(
                  radius: 40,
                  child: Text(
                    name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                name,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              if (p.role != null)
                Text(
                  p.role!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              const SizedBox(height: 16),
              if (p.username != null)
                ListTile(
                  leading: const Icon(Icons.badge_outlined),
                  title: Text(l10n.profileUsername),
                  subtitle: Text(p.username!),
                ),
              ListTile(
                leading: const Icon(Icons.alternate_email),
                title: Text(l10n.profileEmail),
                subtitle: Text(p.email ?? l10n.profileNoEmail),
              ),
              if (p.emailNotifications != null)
                SwitchListTile(
                  key: const Key('profile.emailNotifications'),
                  secondary: const Icon(Icons.mark_email_unread_outlined),
                  title: Text(l10n.profileEmailNotifications),
                  subtitle: Text(l10n.profileEmailNotificationsSubtitle),
                  value: p.emailNotifications!,
                  onChanged: (v) async {
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await ref
                          .read(profileProvider.notifier)
                          .setEmailNotifications(v);
                    } on Object catch (e) {
                      if (context.mounted) {
                        messenger.showSnackBar(
                          SnackBar(content: Text(describeError(l10n, e))),
                        );
                      }
                    }
                  },
                ),
              if (session != null && !demo) ...[
                ListTile(
                  leading: const Icon(Icons.password),
                  title: Text(l10n.passwordChangeTitle),
                  onTap: () => changePassword(context, ref, session),
                ),
                ListTile(
                  leading: const Icon(Icons.open_in_browser),
                  title: Text(l10n.profileEditOnWebsite),
                  subtitle: Text(l10n.profileEditOnWebsiteSubtitle),
                  onTap: () => openLink(context, '${session.account.host}/v2/'),
                ),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ],
    );
  }
}
