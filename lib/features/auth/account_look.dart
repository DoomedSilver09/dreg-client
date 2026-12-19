import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/auth_api.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import 'accounts.dart';
import 'session.dart';

/// The colours an account can have, so a parent sees at a glance whose
/// data is open.
const accountColors = <Color>[
  Colors.blue,
  Colors.teal,
  Colors.green,
  Colors.orange,
  Colors.pink,
  Colors.purple,
  Colors.red,
  Colors.brown,
];

/// The signed-in account as saved (with nickname and colour), or null.
final currentAccountProvider = Provider<Account?>((ref) {
  final account = ref.watch(sessionProvider.select((s) => s?.account));
  if (account == null) return null;
  return ref
          .watch(savedAccountsProvider)
          .where((a) => a.id == account.id)
          .firstOrNull ??
      account;
});

/// More than one real account saved: notifications, widgets and the app
/// bar then say which account they are about.
final multipleAccountsProvider = Provider<bool>(
  (ref) => hasMultipleAccounts(ref.watch(savedAccountsProvider)),
);

/// Round avatar with the account's initial, in its colour.
class AccountAvatar extends StatelessWidget {
  const AccountAvatar(this.account, {super.key, this.radius});

  final Account? account;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = account?.label ?? '';
    final color = account?.color;
    final scheme = color == null
        ? theme.colorScheme
        : ColorScheme.fromSeed(
            seedColor: accountColors[color],
            brightness: theme.brightness,
          );
    return CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      child: Text(
        label.isEmpty ? '?' : label.characters.first.toUpperCase(),
        style: radius != null && radius! < 16
            ? theme.textTheme.labelMedium?.copyWith(
                color: scheme.onPrimaryContainer,
              )
            : null,
      ),
    );
  }
}

/// Switches to [account]; opens the sign-in page when it needs the
/// password (not saved, two-factor, wrong). [onDone] runs once the switch
/// is over, before navigating (e.g. to close a sheet); [onFailed] on a
/// network error. Returns whether it worked.
Future<bool> switchAccount(
  BuildContext context,
  WidgetRef ref,
  Account account, {
  String then = '/dashboard',
  VoidCallback? onDone,
  VoidCallback? onFailed,
}) async {
  final router = GoRouter.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  try {
    final result = await ref.read(sessionProvider.notifier).switchTo(account);
    onDone?.call();
    if (result is LoginSuccess) {
      router.go(then);
      return true;
    }
    // Two-factor, expired or wrong password: sign in by hand.
    router.push('/login?add=1', extra: account);
  } on PasswordNeeded {
    onDone?.call();
    router.push('/login?add=1', extra: account);
  } on Object catch (e) {
    onFailed?.call();
    messenger.showSnackBar(SnackBar(content: Text(describeError(l10n, e))));
  }
  return false;
}

/// Opens a route from a notification. Notifications about another saved
/// account carry `account=<id>`: switch to it first.
Future<void> openRouteForAccount(
  BuildContext context,
  WidgetRef ref,
  String route,
) async {
  final uri = Uri.tryParse(route);
  if (uri == null) return;
  final id = uri.queryParameters['account'];
  final target = Uri(
    path: uri.path,
    queryParameters: {
      for (final e in uri.queryParameters.entries)
        if (e.key != 'account') e.key: e.value,
    },
  ).toString().replaceFirst(RegExp(r'\?$'), '');
  final current = ref.read(sessionProvider)?.account.id;
  final account = ref
      .read(savedAccountsProvider)
      .where((a) => a.id == id)
      .firstOrNull;
  if (id == null || id == current || account == null) {
    GoRouter.of(context).go(target);
    return;
  }
  await switchAccount(context, ref, account, then: target);
}

/// Dialog: nickname and colour of a saved account.
Future<void> showAccountLookDialog(
  BuildContext context,
  WidgetRef ref,
  Account account,
) async {
  final result = await showDialog<({String name, int? color})>(
    context: context,
    builder: (_) => _LookDialog(account: account),
  );
  if (result == null) return;
  await ref
      .read(sessionProvider.notifier)
      .updateLook(account, nickname: result.name, color: result.color);
}

class _LookDialog extends StatefulWidget {
  const _LookDialog({required this.account});

  final Account account;

  @override
  State<_LookDialog> createState() => _LookDialogState();
}

class _LookDialogState extends State<_LookDialog> {
  late final _name = TextEditingController(text: widget.account.nickname);
  late int? _color = widget.account.color;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop(context, (name: _name.text, color: _color));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    Widget swatch(int? index) {
      final selected = _color == index;
      final scheme = index == null
          ? theme.colorScheme
          : ColorScheme.fromSeed(
              seedColor: accountColors[index],
              brightness: theme.brightness,
            );
      return Semantics(
        selected: selected,
        button: true,
        label: index == null
            ? l10n.accountColorAuto
            : l10n.accountColorNumber(index + 1),
        child: InkResponse(
          key: Key('account.color.${index ?? 'auto'}'),
          onTap: () => setState(() => _color = index),
          radius: 24,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.primaryContainer,
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 3 : 1,
              ),
            ),
            child: selected
                ? Icon(Icons.check, color: scheme.onPrimaryContainer)
                : index == null
                ? Icon(
                    Icons.format_color_reset_outlined,
                    size: 18,
                    color: scheme.onPrimaryContainer,
                  )
                : null,
          ),
        ),
      );
    }

    return AlertDialog(
      title: Text(l10n.accountEditTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('account.nickname'),
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              maxLength: 30,
              decoration: InputDecoration(
                labelText: l10n.accountNickname,
                hintText: widget.account.displayName ?? widget.account.username,
                helperText: l10n.accountNicknameHelper,
                helperMaxLines: 3,
              ),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 16),
            Text(l10n.accountColor, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                swatch(null),
                for (var i = 0; i < accountColors.length; i++) swatch(i),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('account.save'),
          onPressed: _save,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
