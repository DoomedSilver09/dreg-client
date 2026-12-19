import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/school_host.dart';
import '../../l10n/app_localizations.dart';
import 'account_look.dart';
import 'session.dart';

/// Bottom sheet listing saved accounts: switch, add, or remove.
Future<void> showAccountSwitcher(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _AccountSheet(),
    );

class _AccountSheet extends ConsumerStatefulWidget {
  const _AccountSheet();

  @override
  ConsumerState<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends ConsumerState<_AccountSheet> {
  String? _switching;

  Future<void> _switch(Account account) async {
    final navigator = Navigator.of(context);
    setState(() => _switching = account.id);
    await switchAccount(
      context,
      ref,
      account,
      onDone: navigator.pop,
      onFailed: () {
        if (mounted) setState(() => _switching = null);
      },
    );
  }

  Future<void> _remove(Account account) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.accountRemoveTitle),
        content: Text(l10n.accountRemoveBody(account.label)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.accountRemove),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(sessionProvider.notifier).forget(account);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final current = ref.watch(currentAccountProvider);
    final saved = ref.watch(savedAccountsProvider);
    // The demo (or an account whose saving failed) is not in the saved list.
    final accounts = [
      if (current != null && !saved.any((a) => a.id == current.id)) current,
      ...saved,
    ];
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              l10n.accounts,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          for (final a in accounts)
            ListTile(
              key: Key('account.${a.username}'),
              leading: AccountAvatar(a),
              title: Text(a.label),
              subtitle: Text(
                a.isDemo
                    ? SchoolHost.shortName(a.host)
                    : [
                        if (a.nickname != null)
                          a.displayName ?? a.username
                        else
                          a.username,
                        SchoolHost.shortName(a.host),
                      ].join(' · '),
              ),
              selected: a.id == current?.id,
              trailing: _switching == a.id
                  ? const SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!a.isDemo)
                          IconButton(
                            key: Key('account.edit.${a.username}'),
                            tooltip: l10n.accountEdit,
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () =>
                                showAccountLookDialog(context, ref, a),
                          ),
                        if (a.id == current?.id)
                          const Padding(
                            padding: EdgeInsets.all(12),
                            child: Icon(Icons.check),
                          )
                        else
                          IconButton(
                            tooltip: l10n.accountRemove,
                            icon: const Icon(Icons.person_remove_outlined),
                            onPressed: () => _remove(a),
                          ),
                      ],
                    ),
              onTap: _switching != null || a.id == current?.id
                  ? null
                  : () => _switch(a),
            ),
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person_add_alt)),
            title: Text(l10n.accountAdd),
            onTap: () {
              Navigator.pop(context);
              context.push('/login?add=1');
            },
          ),
        ],
      ),
    );
  }
}
