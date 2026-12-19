import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/auth_api.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import 'session.dart';

/// Asks for the two-factor code. Returns null if cancelled.
Future<String?> askTwoFactorCode(
  BuildContext context, {
  bool wrongCode = false,
}) => showDialog<String>(
  context: context,
  builder: (_) => _TwoFactorDialog(wrongCode: wrongCode),
);

class _TwoFactorDialog extends StatefulWidget {
  const _TwoFactorDialog({required this.wrongCode});

  final bool wrongCode;

  @override
  State<_TwoFactorDialog> createState() => _TwoFactorDialogState();
}

class _TwoFactorDialogState extends State<_TwoFactorDialog> {
  // Owned by the state, so it outlives the dialog's closing animation.
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() {
    final code = _code.text.trim();
    if (code.isNotEmpty) Navigator.pop(context, code);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.twoFactorTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.twoFactorBody),
          const SizedBox(height: 12),
          TextField(
            key: const Key('login.twoFactor'),
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            decoration: InputDecoration(
              labelText: l10n.twoFactorCode,
              errorText: widget.wrongCode ? l10n.twoFactorWrong : null,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.signIn)),
      ],
    );
  }
}

/// Changes the password. Returns the new password on success.
Future<String?> showChangePasswordDialog(
  BuildContext context, {
  required AuthApi auth,
  required String username,
  String? oldPassword,
  String? reason,
}) => showDialog<String>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _ChangePasswordDialog(
    auth: auth,
    username: username,
    oldPassword: oldPassword,
    reason: reason,
  ),
);

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog({
    required this.auth,
    required this.username,
    this.oldPassword,
    this.reason,
  });

  final AuthApi auth;
  final String username;

  /// Known when the server asked for a new password at sign-in; otherwise
  /// the dialog asks for it.
  final String? oldPassword;
  final String? reason;

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _repeat = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.auth.changePassword(
        username: widget.username,
        oldPassword: widget.oldPassword ?? _old.text,
        newPassword: _new.text,
      );
      if (!mounted) return;
      if (result.ok) {
        Navigator.pop(context, _new.text);
      } else {
        setState(() => _error = result.message ?? l10n.passwordChangeFailed);
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = describeError(l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.passwordChangeTitle),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.oldPassword != null) ...[
              Text(widget.reason ?? l10n.passwordExpired),
              const SizedBox(height: 12),
            ] else
              TextFormField(
                controller: _old,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(labelText: l10n.passwordCurrent),
                validator: (v) =>
                    (v ?? '').isEmpty ? l10n.loginPasswordRequired : null,
              ),
            TextFormField(
              controller: _new,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(labelText: l10n.passwordNew),
              validator: (v) =>
                  (v ?? '').isEmpty ? l10n.loginPasswordRequired : null,
            ),
            TextFormField(
              controller: _repeat,
              obscureText: true,
              decoration: InputDecoration(labelText: l10n.passwordRepeat),
              validator: (v) => v != _new.text ? l10n.passwordMismatch : null,
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _busy ? null : _save, child: Text(l10n.save)),
      ],
    );
  }
}

/// Asks the school to e-mail a password reset link.
Future<void> showPasswordResetDialog(
  BuildContext context, {
  required AuthApi auth,
  String username = '',
}) => showDialog<void>(
  context: context,
  builder: (_) => _ResetDialog(auth: auth, username: username),
);

class _ResetDialog extends StatefulWidget {
  const _ResetDialog({required this.auth, required this.username});

  final AuthApi auth;
  final String username;

  @override
  State<_ResetDialog> createState() => _ResetDialogState();
}

class _ResetDialogState extends State<_ResetDialog> {
  final _form = GlobalKey<FormState>();
  late final _user = TextEditingController(text: widget.username);
  final _email = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _done;

  @override
  void dispose() {
    _user.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final l10n = AppLocalizations.of(context);
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.auth.requestPasswordReset(
        username: _user.text.trim(),
        email: _email.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        if (result.ok) {
          _done = result.message ?? l10n.passwordResetSent;
        } else {
          _error = result.message ?? l10n.passwordResetFailed;
        }
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = describeError(l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_done != null) {
      return AlertDialog(
        title: Text(l10n.passwordResetTitle),
        content: Text(_done!),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.ok),
          ),
        ],
      );
    }
    return AlertDialog(
      title: Text(l10n.passwordResetTitle),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.passwordResetBody),
            const SizedBox(height: 12),
            TextFormField(
              controller: _user,
              autocorrect: false,
              decoration: InputDecoration(labelText: l10n.loginUsername),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? l10n.loginUsernameRequired : null,
            ),
            TextFormField(
              controller: _email,
              autocorrect: false,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: l10n.passwordResetEmail),
              validator: (v) => (v ?? '').contains('@')
                  ? null
                  : l10n.passwordResetEmailInvalid,
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _send,
          child: Text(l10n.passwordResetSend),
        ),
      ],
    );
  }
}

/// Asks for the old and new password, changes it on the server and updates
/// the saved one.
Future<void> changePassword(
  BuildContext context,
  WidgetRef ref,
  Session session,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final done = AppLocalizations.of(context).passwordChanged;
  final newPassword = await showChangePasswordDialog(
    context,
    auth: session.auth,
    username: session.account.username,
  );
  if (newPassword == null) return;
  await ref.read(sessionProvider.notifier).passwordChanged(newPassword);
  messenger.showSnackBar(SnackBar(content: Text(done)));
}
