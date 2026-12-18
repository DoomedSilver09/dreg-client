import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

/// "Unofficial app, not affiliated with the vendor or your school."
///
/// Shown once on first start (it can't be dismissed without confirming) and
/// any time later from Settings → About.
Future<void> showUnofficialNotice(
  BuildContext context, {
  bool firstStart = false,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: !firstStart,
    builder: (context) {
      final l10n = AppLocalizations.of(context);
      return PopScope(
        canPop: !firstStart,
        child: AlertDialog(
          icon: const Icon(Icons.info_outline),
          title: Text(l10n.noticeTitle),
          content: SingleChildScrollView(child: Text(l10n.noticeBody)),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.noticeAccept),
            ),
          ],
        ),
      );
    },
  );
}
