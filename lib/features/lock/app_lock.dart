import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/preferences.dart';
import '../../l10n/app_localizations.dart';

/// Fingerprint, face or device PIN before the app shows anything, on start
/// and after 30 seconds in the background. Android and Windows only; the
/// setting is stored on this device.
class AppLock {
  const AppLock();

  static final _auth = LocalAuthentication();
  static const prefKey = 'settings.appLock';

  bool get platformSupported => AppPlatform.isAndroid || AppPlatform.isWindows;

  Future<bool> available() async {
    if (!platformSupported) return false;
    try {
      return await _auth.isDeviceSupported();
    } on Object {
      return false;
    }
  }

  Future<bool> unlock(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason);
    } on Object {
      return false;
    }
  }
}

final appLockProvider = Provider<AppLock>((ref) => const AppLock());

class AppLockEnabled extends Notifier<bool> {
  @override
  bool build() =>
      ref.read(appLockProvider).platformSupported &&
      (ref.watch(sharedPreferencesProvider).getBool(AppLock.prefKey) ?? false);

  Future<void> set(bool on) async {
    state = on;
    await ref.read(sharedPreferencesProvider).setBool(AppLock.prefKey, on);
  }
}

final appLockEnabledProvider = NotifierProvider<AppLockEnabled, bool>(
  AppLockEnabled.new,
);

class LockGate extends ConsumerStatefulWidget {
  const LockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<LockGate> createState() => _LockGateState();
}

class _LockGateState extends ConsumerState<LockGate> {
  late bool _locked = ref.read(appLockEnabledProvider);
  DateTime? _hiddenAt;
  late final AppLifecycleListener _life;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onHide: () => _hiddenAt = DateTime.now(),
      onShow: () {
        final at = _hiddenAt;
        if (ref.read(appLockEnabledProvider) &&
            at != null &&
            DateTime.now().difference(at) > const Duration(seconds: 30)) {
          setState(() => _locked = true);
          _unlock();
        }
      },
    );
    if (_locked) WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (_asking || !mounted) return;
    _asking = true;
    final ok = await ref
        .read(appLockProvider)
        .unlock(AppLocalizations.of(context).lockReason);
    _asking = false;
    if (ok && mounted) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_locked) return widget.child;
    final l10n = AppLocalizations.of(context);
    return Stack(
      children: [
        // Nothing of the app is visible underneath.
        Offstage(child: widget.child),
        Positioned.fill(
          child: Material(
            key: const Key('lock.screen'),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_outline,
                    size: 64,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.lockTitle,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const Key('lock.unlock'),
                    onPressed: _unlock,
                    icon: const Icon(Icons.fingerprint),
                    label: Text(l10n.lockUnlock),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Settings switch; turning it on asks once to make sure unlocking works.
class AppLockTile extends ConsumerWidget {
  const AppLockTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lock = ref.read(appLockProvider);
    if (!lock.platformSupported) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return FutureBuilder<bool>(
      future: lock.available(),
      builder: (context, snap) {
        if (snap.data != true) return const SizedBox.shrink();
        return SwitchListTile(
          key: const Key('settings.appLock'),
          secondary: const Icon(Icons.fingerprint),
          title: Text(l10n.settingsAppLock),
          subtitle: Text(l10n.settingsAppLockSubtitle),
          value: ref.watch(appLockEnabledProvider),
          onChanged: (on) async {
            if (on && !await lock.unlock(l10n.lockReason)) return;
            await ref.read(appLockEnabledProvider.notifier).set(on);
          },
        );
      },
    );
  }
}
