import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';

/// Opens [url] in the system browser (or the APK installer on Android).
/// Shows a snack bar if nothing could handle it.
Future<void> openLink(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final failed = AppLocalizations.of(context).linkOpenFailed;
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } on Object {
    ok = false;
  }
  if (!ok) messenger?.showSnackBar(SnackBar(content: Text(failed)));
}
