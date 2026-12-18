import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/auth_api.dart';
import '../../core/school_host.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import 'password_dialogs.dart';
import 'session.dart';

/// Sign-in with a school account. Also used to add a second account
/// ([adding]) and to sign in again to a saved account ([account]).
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key, this.adding = false, this.account});

  final bool adding;

  /// Pre-fills school and user name.
  final Account? account;

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _school;
  late final TextEditingController _user;
  final _password = TextEditingController();
  bool _obscure = true;
  bool _remember = true;
  bool _customHost = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final prefill =
        widget.account ??
        (widget.adding ? null : ref.read(sessionProvider.notifier).lastAccount);
    final host = prefill?.host ?? SchoolHost.tfobz;
    _customHost =
        !host.endsWith('.digitalesregister.it') && !SchoolHost.isDemo(host);
    _school = TextEditingController(
      text: _customHost ? host : SchoolHost.shortName(host).toLowerCase(),
    );
    _user = TextEditingController(text: prefill?.username ?? '');
    _remember = prefill?.savePassword ?? true;
  }

  @override
  void dispose() {
    _school.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  SchoolHostResult get _host =>
      parseSchoolHost(_school.text, allowCustom: _customHost);

  bool get _isDemo => _host.origin == SchoolHost.demo;

  String? _schoolError(AppLocalizations l10n) => switch (_host.error) {
    null => null,
    SchoolHostError.empty => l10n.loginSchoolRequired,
    SchoolHostError.invalid => l10n.loginSchoolInvalid,
    SchoolHostError.insecure => l10n.loginSchoolInsecure,
    SchoolHostError.notDigitalesRegister => l10n.loginSchoolNotOfficial,
  };

  Future<void> _submit({String? twoFactorCode}) async {
    final l10n = AppLocalizations.of(context);
    if (!_form.currentState!.validate()) return;
    final host = _host.origin!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(sessionProvider.notifier)
          .signIn(
            host: host,
            username: _user.text.trim(),
            password: _password.text,
            remember: _remember,
            twoFactorCode: twoFactorCode,
          );
      if (!mounted) return;
      switch (result) {
        case LoginSuccess():
          ref.read(authNoticeProvider.notifier).set(null);
          context.go('/dashboard');
        case LoginNeedsTwoFactor(:final wrongCode):
          setState(() => _busy = false);
          final code = await askTwoFactorCode(context, wrongCode: wrongCode);
          if (code != null && mounted) await _submit(twoFactorCode: code);
        case LoginPasswordExpired(:final message):
          setState(() => _busy = false);
          await _changeExpiredPassword(host, message);
        case LoginFailed(:final message):
          setState(() => _error = message ?? l10n.loginFailed);
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = describeError(l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  AuthApi _authFor(String host) =>
      AuthApi(ref.read(transportFactoryProvider)(host), origin: host);

  Future<void> _changeExpiredPassword(String host, String? message) async {
    final newPassword = await showChangePasswordDialog(
      context,
      auth: _authFor(host),
      username: _user.text.trim(),
      oldPassword: _password.text,
      reason: message,
    );
    if (newPassword == null || !mounted) return;
    _password.text = newPassword;
    await _submit();
  }

  Future<void> _forgotPassword() async {
    final host = _host.origin;
    if (host == null || SchoolHost.isDemo(host)) {
      _form.currentState!.validate();
      return;
    }
    await showPasswordResetDialog(
      context,
      auth: _authFor(host),
      username: _user.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final notice = ref.watch(authNoticeProvider);
    final noticeText = switch (notice) {
      AuthNotice.sessionExpired => l10n.noticeSessionExpired,
      AuthNotice.autoLoginFailed => l10n.noticeAutoLoginFailed,
      AuthNotice.offline => l10n.noticeOffline,
      null => null,
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.adding ? l10n.accountAdd : l10n.signIn),
        actions: [
          IconButton(
            tooltip: l10n.navSettings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: AutofillGroup(
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (noticeText != null) ...[
                      Card(
                        color: theme.colorScheme.secondaryContainer,
                        child: ListTile(
                          leading: const Icon(Icons.info_outline),
                          title: Text(noticeText),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    TextFormField(
                      key: const Key('login.school'),
                      controller: _school,
                      enabled: !_busy,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n.loginSchool,
                        helperText: _customHost
                            ? l10n.loginCustomHostHelper
                            : l10n.loginSchoolHelper,
                        prefixIcon: const Icon(Icons.school_outlined),
                      ),
                      validator: (_) => _schoolError(l10n),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        ActionChip(
                          label: const Text('tfobz'),
                          onPressed: _busy
                              ? null
                              : () => setState(() => _school.text = 'tfobz'),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.science_outlined),
                          label: Text(l10n.loginDemoSchool),
                          onPressed: _busy
                              ? null
                              : () => setState(() => _school.text = 'demo'),
                        ),
                      ],
                    ),
                    if (!_isDemo) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('login.username'),
                        controller: _user,
                        enabled: !_busy,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.username],
                        decoration: InputDecoration(
                          labelText: l10n.loginUsername,
                          prefixIcon: const Icon(Icons.person_outline),
                        ),
                        validator: (v) => (v ?? '').trim().isEmpty
                            ? l10n.loginUsernameRequired
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('login.password'),
                        controller: _password,
                        enabled: !_busy,
                        obscureText: _obscure,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        decoration: InputDecoration(
                          labelText: l10n.loginPassword,
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _obscure
                                ? l10n.loginShowPassword
                                : l10n.loginHidePassword,
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                          ),
                        ),
                        validator: (v) => (v ?? '').isEmpty
                            ? l10n.loginPasswordRequired
                            : null,
                        onFieldSubmitted: (_) => _submit(),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _remember,
                        title: Text(l10n.loginRemember),
                        subtitle: Text(l10n.loginRememberHint),
                        onChanged: _busy
                            ? null
                            : (v) => setState(() => _remember = v ?? false),
                      ),
                    ],
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 8),
                        child: Text(
                          _error!,
                          key: const Key('login.error'),
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    const SizedBox(height: 12),
                    FilledButton(
                      key: const Key('login.submit'),
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(_isDemo ? l10n.tryDemo : l10n.signIn),
                    ),
                    if (!_isDemo)
                      TextButton(
                        onPressed: _busy ? null : _forgotPassword,
                        child: Text(l10n.loginForgotPassword),
                      ),
                    const SizedBox(height: 8),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(l10n.loginAdvanced),
                      initiallyExpanded: _customHost,
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _customHost,
                          title: Text(l10n.loginCustomHost),
                          subtitle: Text(l10n.loginCustomHostWarning),
                          onChanged: _busy
                              ? null
                              : (v) => setState(() => _customHost = v),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
