import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../api/api_transport.dart';

/// A short, user-facing explanation of [error]. Details go to the debug log
/// only (never credentials: transports don't put request bodies in errors).
String describeError(AppLocalizations l10n, Object error) {
  final cause = unwrapError(error);
  debugPrint('dreg: $cause');
  return switch (cause) {
    NetworkException() => l10n.errorOffline,
    SessionExpiredException() => l10n.errorSessionExpired,
    _ => l10n.errorLoadFailed,
  };
}

/// Riverpod wraps errors of failed dependencies; this returns the cause.
Object unwrapError(Object error) =>
    error is ProviderException ? unwrapError(error.exception) : error;

/// Shows a spinner, an error with "Try again", or [data].
class AsyncBody<T> extends StatelessWidget {
  const AsyncBody({
    super.key,
    required this.value,
    required this.data,
    required this.onRetry,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    // Keep showing old data while refreshing or after a failed refresh.
    if (value.hasValue) return data(value.requireValue);
    if (value.hasError) {
      return ErrorView(error: value.error!, onRetry: onRetry);
    }
    return const Center(child: CircularProgressIndicator());
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              unwrapError(error) is NetworkException
                  ? Icons.cloud_off
                  : Icons.error_outline,
              size: 48,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              describeError(l10n, error),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }
}

/// Centered icon + text for "nothing here".
class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.outline),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

/// Limits content width on wide windows.
class MaxWidth extends StatelessWidget {
  const MaxWidth({super.key, this.width = 840, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      // Full width up to [width], so headings stay left-aligned.
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

/// Pull to refresh: a failure keeps the shown data and appears as a snack
/// bar instead.
Future<void> refreshWithSnack(
  BuildContext context,
  Future<void> Function() refresh,
) async {
  try {
    await refresh();
  } on Object catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(describeError(AppLocalizations.of(context), e))),
      );
    }
  }
}
